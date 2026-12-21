<?php

use App\Http\Controllers\Web\ComplianceController;
use Illuminate\Support\Facades\Route;

Route::get('/', function () {
    return view('welcome');
});

Route::get('/privacy', [ComplianceController::class, 'privacy'])->name('compliance.privacy');
Route::get('/account/delete', [ComplianceController::class, 'deleteForm'])->name('compliance.account-delete');
Route::post('/account/delete', [ComplianceController::class, 'submitDeleteRequest'])->name('compliance.account-delete.submit');
