<?php

namespace Tests\Feature;

use Illuminate\Support\Facades\Route;
use PHPUnit\Framework\Attributes\DataProvider;
use Tests\TestCase;

/** The visitor's address is only believed from our own proxy. */
class TrustedProxiesTest extends TestCase
{
    /** @return array<string, mixed> what the application sees */
    private function seenFrom(string $remoteAddress, string $forwardedFor): array
    {
        Route::get('/api/test-address', fn () => [
            'ip' => request()->ip(),
            'secure' => request()->isSecure(),
            'host' => request()->getHost(),
        ])->middleware('api');

        return $this->withServerVariables(['REMOTE_ADDR' => $remoteAddress])
            ->getJson('/api/test-address', [
                'X-Forwarded-For' => $forwardedFor,
                'X-Forwarded-Proto' => 'https',
                'X-Forwarded-Host' => 'evil.example',
            ])->assertOk()->json();
    }

    public function test_a_stranger_cannot_fake_their_address(): void
    {
        $seen = $this->seenFrom('203.0.113.9', '1.2.3.4');

        $this->assertSame('203.0.113.9', $seen['ip']);
        $this->assertFalse($seen['secure']);
    }

    /** @return array<string, array{string}> */
    public static function proxies(): array
    {
        return [
            'same machine' => ['127.0.0.1'],
            '10/8' => ['10.4.5.6'],
            '172.16/12, as docker uses' => ['172.18.0.3'],
            '192.168/16' => ['192.168.1.2'],
        ];
    }

    #[DataProvider('proxies')]
    public function test_our_own_proxy_is_believed(string $proxy): void
    {
        // A visitor who writes the header themself only adds an address on the left.
        $seen = $this->seenFrom($proxy, '1.2.3.4, 198.51.100.7');

        $this->assertSame('198.51.100.7', $seen['ip']);
        $this->assertTrue($seen['secure']);
        $this->assertNotSame('evil.example', $seen['host']);
    }

    public function test_an_address_just_outside_the_private_ranges_is_a_stranger(): void
    {
        $this->assertSame('172.32.0.1', $this->seenFrom('172.32.0.1', '1.2.3.4')['ip']);
    }
}
