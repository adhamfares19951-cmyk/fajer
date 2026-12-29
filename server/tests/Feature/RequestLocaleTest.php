<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class RequestLocaleTest extends TestCase
{
    use RefreshDatabase;

    private function login(array $headers)
    {
        return $this->withHeaders($headers)->postJson('/api/v1/auth/login', [
            'email' => 'nobody@andalus.test',
            'password' => 'wrong-password',
            'device_name' => 'phpunit',
            'device_id' => 'dev-locale',
        ])->assertUnprocessable()->json('errors.email.0');
    }

    public function test_a_failed_login_answers_in_the_language_of_the_app(): void
    {
        $arabic = 'البريد أو كلمة المرور غير صحيحة.';

        $this->assertSame($arabic, $this->login(['Accept-Language' => 'ar']));
        $this->assertSame(
            'These credentials do not match our records.',
            $this->login(['Accept-Language' => 'en']),
        );
        // A language we don't have, a full browser header and no answer at all.
        $this->assertSame($arabic, $this->login(['Accept-Language' => 'fr']));
        $this->assertSame(
            'These credentials do not match our records.',
            $this->login(['Accept-Language' => 'en-US,en;q=0.9,ar;q=0.5']),
        );
    }

    public function test_register_errors_are_arabic_with_arabic_field_names(): void
    {
        User::factory()->create(['email' => 'taken@andalus.test']);

        $errors = $this->withHeaders(['Accept-Language' => 'ar'])->postJson('/api/v1/auth/register', [
            'name' => 'ab',
            'email' => 'taken@andalus.test',
            'password' => 'short',
            'city_name' => 'x',
        ])->assertUnprocessable()->json('errors');

        $this->assertSame('حقل الاسم يجب أن يكون 3 أحرف على الأقل.', $errors['name'][0]);
        $this->assertSame('البريد الإلكتروني مستخدم من قبل.', $errors['email'][0]);
        $this->assertSame('حقل كلمة المرور يجب أن يكون 8 أحرف على الأقل.', $errors['password'][0]);
        $this->assertSame('حقل اسم المدينة يجب أن يكون 2 أحرف على الأقل.', $errors['city_name'][0]);
        $this->assertSame('حقل اسم الجهاز مطلوب.', $errors['device_name'][0]);
    }

    public function test_every_rule_the_api_uses_has_an_arabic_line(): void
    {
        $arabic = require lang_path('ar/validation.php');
        $names = array_keys(require lang_path('en/validation.php'));

        $used = [];
        foreach (new \RecursiveIteratorIterator(new \RecursiveDirectoryIterator(app_path('Http'))) as $file) {
            if ($file->getExtension() !== 'php') {
                continue;
            }
            preg_match_all("/=> \[((?:[^\[\]]|\[[^\]]*\])*)\]/", (string) file_get_contents($file->getPathname()), $rules);
            preg_match_all("/['|]([a-z_]+)(?=[:'|])/", implode(' ', $rules[1]), $found);
            $used = [...$used, ...$found[1]];
        }

        $used = array_intersect(array_unique($used), $names);
        $this->assertContains('required', $used);
        $this->assertSame([], array_values(array_diff($used, array_keys($arabic))));
    }
}
