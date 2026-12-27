<?php

use App\Models\User;
use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->timestamp('last_active_at')->nullable()->after('remember_token');
            $table->index('last_active_at', 'users_last_active_at_idx');
        });

        // Backfill existing users from latest personal_access_tokens.last_used_at, falling back to users.created_at.
        // Standard SQL compatible with both SQLite and MySQL 8.
        DB::statement(
            'UPDATE users
             SET last_active_at = COALESCE(
                 (SELECT MAX(last_used_at)
                  FROM personal_access_tokens
                  WHERE tokenable_type = ?
                    AND tokenable_id = users.id
                    AND last_used_at IS NOT NULL),
                 created_at
             )
             WHERE last_active_at IS NULL',
            [User::class],
        );
    }

    public function down(): void
    {
        Schema::table('users', function (Blueprint $table) {
            $table->dropIndex('users_last_active_at_idx');
            $table->dropColumn('last_active_at');
        });
    }
};
