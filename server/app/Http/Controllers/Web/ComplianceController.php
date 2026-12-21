<?php

namespace App\Http\Controllers\Web;

use App\Game\Services\AccountDeletionService;
use App\Http\Controllers\Controller;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\View\View;

class ComplianceController extends Controller
{
    /** GET /privacy — Bilingual Arabic/English Privacy Policy page (Google Play requirement). */
    public function privacy(): View
    {
        return view('compliance.privacy');
    }

    /** GET /account/delete — Bilingual Account Deletion info + web request form (works even after uninstall). */
    public function deleteForm(): View
    {
        return view('compliance.account-delete');
    }

    /** POST /account/delete — Submit a web account deletion request by email & player name. */
    public function submitDeleteRequest(Request $request, AccountDeletionService $deletion): RedirectResponse
    {
        $data = $request->validate([
            'email' => ['required', 'string', 'email', 'max:255'],
            'player_name' => ['required', 'string', 'min:2', 'max:60'],
            'reason' => ['nullable', 'string', 'max:300'],
        ]);

        $deletion->submitWebDeletionRequest(
            $data['email'],
            $data['player_name'],
            $data['reason'] ?? null,
        );

        return redirect()
            ->route('compliance.account-delete')
            ->with('status', 'submitted');
    }
}
