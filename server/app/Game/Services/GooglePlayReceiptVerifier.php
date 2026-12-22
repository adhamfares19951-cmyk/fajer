<?php

namespace App\Game\Services;

use App\Game\Config\GameConfig;
use App\Game\Exceptions\GameRuleViolation;
use Illuminate\Support\Facades\Http;

/**
 * Verifies Google Play purchase tokens on the server (CLAUDE.md §16 & §19c).
 *
 * Supports two modes via `config('game.shop.billing_mode')`:
 * - `fake`: local/dev mode (accepts non-empty tokens unless prefixed with `invalid_`).
 * - `google_play`: real Google Play Developer API v3 verification via Service Account JWT
 *   (ready to enable once Play Console + Service Account JSON are configured).
 */
class GooglePlayReceiptVerifier
{
    /**
     * @return array{platform: string, verified: bool, raw: array<string, mixed>}
     */
    public function verify(string $productId, string $purchaseToken, bool $isSubscription = false): array
    {
        $cfg = GameConfig::shopConfig();
        $mode = (string) ($cfg['billing_mode'] ?? 'fake');

        if ($mode === 'fake') {
            if (app()->isProduction()) {
                throw new GameRuleViolation(
                    'fake_billing_forbidden_in_production',
                    'Fake billing mode is strictly forbidden in production.',
                );
            }

            return $this->verifyFake($productId, $purchaseToken);
        }

        return $this->verifyGooglePlay($productId, $purchaseToken, $isSubscription, $cfg['google_play'] ?? []);
    }

    /** @return array{platform: string, verified: bool, raw: array<string, mixed>} */
    private function verifyFake(string $productId, string $purchaseToken): array
    {
        if (trim($purchaseToken) === '' || str_starts_with($purchaseToken, 'invalid_')) {
            throw new GameRuleViolation('invalid_receipt', 'Fake billing rejected this purchase token.');
        }

        return [
            'platform' => 'fake',
            'verified' => true,
            'raw' => [
                'mode' => 'fake',
                'product_id' => $productId,
                'order_id' => 'FAKE-' . substr(hash('sha256', $purchaseToken), 0, 12),
            ],
        ];
    }

    /**
     * Real Google Play Developer API v3 verification using a Service Account JSON key.
     *
     * @param  array<string, mixed>  $gpCfg
     * @return array{platform: string, verified: bool, raw: array<string, mixed>}
     */
    private function verifyGooglePlay(string $productId, string $purchaseToken, bool $isSubscription, array $gpCfg): array
    {
        $enabled = (bool) ($gpCfg['enabled'] ?? false);
        $jsonPath = (string) ($gpCfg['service_account_json'] ?? '');
        $packageName = (string) ($gpCfg['package_name'] ?? '');

        if (! $enabled || $jsonPath === '' || ! is_file($jsonPath) || $packageName === '') {
            throw new GameRuleViolation(
                'google_play_not_configured',
                'Google Play Billing service account is not configured yet.',
            );
        }

        $sa = json_decode((string) file_get_contents($jsonPath), true);
        if (! is_array($sa) || empty($sa['client_email']) || empty($sa['private_key'])) {
            throw new GameRuleViolation('google_play_not_configured', 'Invalid Google Play service account JSON.');
        }

        $accessToken = $this->fetchGoogleAccessToken($sa['client_email'], $sa['private_key']);
        $segment = $isSubscription ? 'subscriptions' : 'products';
        $url = sprintf(
            'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/%s/purchases/%s/%s/tokens/%s',
            rawurlencode($packageName),
            $segment,
            rawurlencode($productId),
            rawurlencode($purchaseToken),
        );

        $response = Http::withToken($accessToken)->timeout(10)->get($url);
        if (! $response->successful()) {
            throw new GameRuleViolation('invalid_receipt', 'Google Play rejected the purchase token.');
        }

        $body = $response->json() ?? [];
        // For products: purchaseState === 0 means Purchased. For subscriptions: paymentState === 1 or 2.
        $valid = $isSubscription
            ? in_array($body['paymentState'] ?? null, [1, 2], true)
            : ((int) ($body['purchaseState'] ?? -1) === 0);

        if (! $valid) {
            throw new GameRuleViolation('invalid_receipt', 'Purchase is not in a valid purchased state.');
        }

        return [
            'platform' => 'google_play',
            'verified' => true,
            'raw' => $body,
        ];
    }

    private function fetchGoogleAccessToken(string $clientEmail, string $privateKey): string
    {
        $now = time();
        $header = $this->base64UrlEncode((string) json_encode(['alg' => 'RS256', 'typ' => 'JWT']));
        $claims = $this->base64UrlEncode((string) json_encode([
            'iss' => $clientEmail,
            'scope' => 'https://www.googleapis.com/auth/androidpublisher',
            'aud' => 'https://oauth2.googleapis.com/token',
            'iat' => $now,
            'exp' => $now + 3600,
        ]));

        $signature = '';
        $ok = openssl_sign("{$header}.{$claims}", $signature, $privateKey, OPENSSL_ALGO_SHA256);
        if (! $ok) {
            throw new GameRuleViolation('google_play_not_configured', 'Unable to sign Google Play service account JWT.');
        }

        $jwt = "{$header}.{$claims}." . $this->base64UrlEncode($signature);

        $tokenRes = Http::asForm()->timeout(10)->post('https://oauth2.googleapis.com/token', [
            'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer',
            'assertion' => $jwt,
        ]);

        if (! $tokenRes->successful() || empty($tokenRes->json('access_token'))) {
            throw new GameRuleViolation('google_play_auth_failed', 'Failed to obtain Google Play OAuth token.');
        }

        return (string) $tokenRes->json('access_token');
    }

    private function base64UrlEncode(string $data): string
    {
        return rtrim(strtr(base64_encode($data), '+/', '-_'), '=');
    }
}
