<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>حذف الحساب — فجر الأندلس | Delete Account — Fajr al-Andalus</title>
    <style>
        body { font-family: system-ui, -apple-system, sans-serif; background: #0e1621; color: #f5f0e6; margin: 0; padding: 24px; line-height: 1.7; }
        .wrap { max-width: 780px; margin: 0 auto; background: #152232; border: 1px solid #d9a44155; border-radius: 14px; padding: 28px; }
        h1, h2 { color: #f3cf7a; }
        .ok { background: #1f4d36; border: 1px solid #63bd69; padding: 12px 16px; border-radius: 10px; margin-bottom: 18px; }
        .err { background: #5a1f1a; border: 1px solid #ff8a80; padding: 12px 16px; border-radius: 10px; margin-bottom: 18px; }
        label { display: block; margin-top: 12px; font-weight: 700; color: #f3cf7a; }
        input, textarea { width: 100%; box-sizing: border-box; margin-top: 4px; padding: 10px; border-radius: 8px; border: 1px solid #d9a44166; background: #0b131d; color: #fff; }
        button { margin-top: 16px; background: #b33a2e; color: #fff; border: 0; padding: 12px 20px; border-radius: 8px; font-weight: 800; cursor: pointer; }
        a { color: #63bd69; }
        hr { border: 0; border-top: 1px solid #d9a44144; margin: 28px 0; }
        .en { direction: ltr; text-align: left; }
    </style>
</head>
<body>
<div class="wrap">
    <h1>طلب حذف الحساب — فجر الأندلس</h1>

    @if (session('status') === 'submitted')
        <div class="ok">
            تم استلام طلب حذف حسابك بنجاح. سيتم التحقق منه وحذف بياناتك نهائياً خلال <strong>7 أيام عمل</strong>.<br>
            Your account deletion request has been received and will be processed within <strong>7 days</strong>.
        </div>
    @endif

    @if ($errors->any())
        <div class="err">
            <ul>
                @foreach ($errors->all() as $error)
                    <li>{{ $error }}</li>
                @endforeach
            </ul>
        </div>
    @endif

    <h2>ماذا يُحذف وخلال كم يوم؟</h2>
    <ul>
        <li><strong>الحذف الفوري من داخل التطبيق:</strong> يُحذف الحساب والمدينة والمباني والجيوش والأبطال والحيوانات ورسائل دردشة التحالف ورموز الإشعارات فوراً، وتُنقل قيادة التحالف تلقائياً للأعلى رتبة ونشاطاً إذا كنت قائداً. (تُحفظ رسائل الدردشة في الأصل لمدة <strong>14 يوماً</strong> فقط.)</li>
        <li><strong>الحذف عبر نموذج الويب (حتى لو حذفت اللعبة):</strong> تُراجع الطلبات وتُنفّذ نهائياً خلال <strong>7 أيام</strong> كحد أقصى.</li>
        <li><strong>البيانات المجهّلة وسجلات الإشراف:</strong> تُزال جميع المعرّفات الشخصية (البريد، الاسم، معرّف الجهاز، وعنوان الـ IP) من سجلات التدقيق وسجلات التحالف، وتُفصل سجلات الشراء عن حسابك (<code>user_id = null</code>) مع الاحتفاظ فقط ببيانات الفاتورة المجهّلة (المنتج، المبلغ، التاريخ، رمز الطلب) لمتطلبات المحاسبة. كما تبقى نسخة أي رسالة دردشة سبق الإبلاغ عنها محفوظة داخل سجل البلاغ لأغراض الإشراف.</li>
    </ul>

    <form method="POST" action="{{ route('compliance.account-delete.submit') }}">
        @csrf
        <label for="email">البريد الإلكتروني المسجّل / Registered Email</label>
        <input id="email" name="email" type="email" value="{{ old('email') }}" required>

        <label for="player_name">اسم الأمير في اللعبة / In-Game Emir Name</label>
        <input id="player_name" name="player_name" type="text" value="{{ old('player_name') }}" required>

        <label for="reason">السبب (اختياري) / Reason (optional)</label>
        <textarea id="reason" name="reason" rows="3">{{ old('reason') }}</textarea>

        <button type="submit">إرسال طلب حذف الحساب / Submit Deletion Request</button>
    </form>

    <hr>

    <div class="en">
        <h2>What is deleted &amp; timeline (English)</h2>
        <ul>
            <li><strong>In-app deletion:</strong> Immediate permanent removal of your account, city, buildings, troops, heroes, pets, alliance chat messages, and FCM push tokens. Alliance leadership is transferred automatically if you are the leader. (Alliance chat messages are normally retained for <strong>14 days</strong>.)</li>
            <li><strong>Web request (even after uninstalling the game):</strong> Processed permanently within <strong>7 days</strong>.</li>
            <li><strong>Anonymized logs, moderation &amp; billing records:</strong> Personal identifiers (email, player name, device ID, IP address) are stripped from audit and alliance logs. Purchase receipts are unlinked from your account (<code>user_id = null</code>) and retained only as anonymized accounting records (product ID, amount, date, order ID). Snapshots of previously reported chat messages remain in moderation reports for review even after the message or account is deleted.</li>
        </ul>
        <p><a href="{{ route('compliance.privacy') }}">Read Privacy Policy / سياسة الخصوصية</a></p>
    </div>
</div>
</body>
</html>
