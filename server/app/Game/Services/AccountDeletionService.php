<?php

namespace App\Game\Services;

use App\Models\AccountDeletionRequest;
use App\Models\Alliance;
use App\Models\AllianceEvent;
use App\Models\AllianceMember;
use App\Models\AntiCheatAuditLog;
use App\Models\ArmyPreset;
use App\Models\City;
use App\Models\ContentReport;
use App\Models\DeviceToken;
use App\Models\InventoryItem;
use App\Models\MapFavorite;
use App\Models\March;
use App\Models\Purchase;
use App\Models\User;
use Illuminate\Support\Facades\DB;

/**
 * Handles Google Play compliant account deletion & data anonymization (CLAUDE.md §19c & §23).
 *
 * - Transfers Alliance leadership (R5 -> next highest rank & most recently active member)
 *   or dissolves the alliance if the deleted player was its sole member.
 * - Cascades/deletes all player-owned game tables, tokens, and FCM device tokens.
 * - Anonymizes audit logs & alliance event actor names so no PII remains.
 */
class AccountDeletionService
{
    public function deleteUser(User $user): void
    {
        // Resolve any due incoming PvP attacks on this user's cities or hosts they reinforce BEFORE returning/deleting.
        $marchService = app(MarchService::class);
        $userCityIds = $user->cities()->pluck('id')->map(fn ($id) => (int) $id)->all();
        $reinforcedHostIds = $userCityIds === []
            ? []
            : March::query()
                ->whereIn('city_id', $userCityIds)
                ->whereIn('purpose', [March::PURPOSE_REINFORCE, 'attack_city'])
                ->whereIn('status', [March::STATUS_MARCHING, March::STATUS_GARRISONED])
                ->whereNotNull('target_city_id')
                ->pluck('target_city_id')
                ->all();
        $marchService->resolveDueAttacksOnCities(array_merge($userCityIds, $reinforcedHostIds));

        // Item 16: Return allied troops garrisoned/marching to any of this user's cities BEFORE deleting cities
        // (target_city_id becomes null on delete, so allied troops must already be returning).
        // Batch 20b Rule 17: Cancel pre-launch rallies & withdraw from gathering rallies; post-launch rallies continue.
        $rallyService = app(RallyService::class);
        foreach ($userCityIds as $cityId) {
            $marchService->returnIncomingReinforcementsForHost($cityId);
            $rallyService->handleCityDeleting($cityId);
        }

        DB::transaction(function () use ($user) {
            $cities = $user->cities()->get();
            $namesToAnonymize = array_values(array_filter(array_unique(array_merge(
                [$user->name],
                $cities->pluck('name')->all(),
            ))));

            foreach ($cities as $city) {
                $this->handleAllianceOnCityDelete($city);
            }

            // Anonymize alliance activity log actor names.
            if (! empty($namesToAnonymize)) {
                AllianceEvent::query()
                    ->whereIn('actor_name', $namesToAnonymize)
                    ->update(['actor_name' => 'أمير محذوف']);
            }

            // Anonymize anti-cheat audit logs referencing this user (strip PII: user_id, target_user_id, device_id, ip).
            AntiCheatAuditLog::query()
                ->where('user_id', $user->id)
                ->orWhere('target_user_id', $user->id)
                ->update([
                    'user_id' => null,
                    'target_user_id' => null,
                    'device_id' => null,
                    'ip_address' => null,
                ]);

            // Mark any pending web deletion requests for this email as completed.
            AccountDeletionRequest::query()
                ->where('email', $user->email)
                ->where('status', AccountDeletionRequest::STATUS_PENDING)
                ->update([
                    'status' => AccountDeletionRequest::STATUS_COMPLETED,
                    'processed_at' => now(),
                ]);

            // Anonymize purchase records for legal/accounting retention:
            // unlink user_id and strip raw payload while keeping product_id, amount_cents, currency, order_id, created_at.
            Purchase::query()
                ->where('user_id', $user->id)
                ->update([
                    'user_id' => null,
                    'payload' => null,
                ]);

            // Unlink moderation reports submitted by this user.
            ContentReport::query()
                ->where('reporter_user_id', $user->id)
                ->update(['reporter_user_id' => null]);

            // Revoke all Sanctum tokens & remove FCM push tokens.
            DeviceToken::query()->where('user_id', $user->id)->delete();
            $user->tokens()->delete();

            // Delete cities explicitly (cascades buildings, resources, troops, heroes, emir, pets, marches, presets, favorites, tutorial, etc.).
            foreach ($cities as $city) {
                // Safety net: ensure any last-millisecond incoming reinforcement is flipped to returning before target_city_id becomes null.
                $incoming = March::query()
                    ->where('target_city_id', $city->id)
                    ->where('purpose', March::PURPOSE_REINFORCE)
                    ->whereIn('status', [March::STATUS_MARCHING, March::STATUS_GARRISONED])
                    ->orderBy('id')
                    ->lockForUpdate()
                    ->get();
                $now = now();
                foreach ($incoming as $m) {
                    $fullTravel = max(1, (int) $m->departs_at->diffInSeconds($m->arrives_at));
                    $m->status = March::STATUS_RETURNING;
                    $m->returns_at = $now->copy()->addSeconds($fullTravel);
                    $m->save();
                }

                // Explicitly remove outgoing marches so sender account deletion frees allies' Embassy capacity immediately.
                March::query()->where('city_id', $city->id)->delete();

                ArmyPreset::query()->where('city_id', $city->id)->delete();
                MapFavorite::query()->where('city_id', $city->id)->delete();
                InventoryItem::query()->where('city_id', $city->id)->delete();
                $city->delete();
            }

            // Delete user (cascades wallet & vip; purchases remain anonymized with user_id = null).
            $user->delete();
        });
    }

    public function submitWebDeletionRequest(string $email, string $playerName, ?string $reason = null): AccountDeletionRequest
    {
        return AccountDeletionRequest::query()->create([
            'email' => strtolower(trim($email)),
            'player_name' => trim($playerName),
            'reason' => $reason !== null && trim($reason) !== '' ? trim($reason) : null,
            'status' => AccountDeletionRequest::STATUS_PENDING,
        ]);
    }

    private function handleAllianceOnCityDelete(City $city): void
    {
        $member = AllianceMember::query()->where('city_id', $city->id)->lockForUpdate()->first();
        if ($member === null) {
            return;
        }

        $alliance = Alliance::query()->lockForUpdate()->find($member->alliance_id);
        if ($alliance === null) {
            $member->delete();

            return;
        }

        $wasLeader = $member->rank >= AllianceMember::RANK_R5 || (int) $alliance->leader_city_id === (int) $city->id;

        if ($wasLeader) {
            // Find next leader strictly by R4 -> R3 -> R2 -> R1, then latest last_active_at, then earliest joined_at.
            $successor = AllianceMember::query()
                ->where('alliance_id', $alliance->id)
                ->where('id', '!=', $member->id)
                ->orderByDesc('rank')
                ->orderByDesc('last_active_at')
                ->orderBy('joined_at')
                ->lockForUpdate()
                ->first();

            if ($successor === null) {
                // Sole member: dissolve the empty alliance.
                $alliance->delete();

                return;
            }

            $successor->rank = AllianceMember::RANK_R5;
            $successor->save();

            $alliance->leader_city_id = $successor->city_id;
            $alliance->save();

            $successorCity = City::find($successor->city_id);
            AllianceEvent::query()->create([
                'alliance_id' => $alliance->id,
                'type' => 'leadership_transferred',
                'actor_name' => $successorCity?->name ?? 'Leader',
                'data' => ['reason' => 'previous_leader_deleted'],
            ]);
        }

        $member->delete();

        $remainingPower = (int) City::query()
            ->whereIn('id', AllianceMember::query()->where('alliance_id', $alliance->id)->pluck('city_id'))
            ->sum('power');
        $alliance->power = $remainingPower;
        $alliance->save();
    }
}
