<?php

/*
| Arabic text for the validation rules the API uses. A rule missing here falls back to
| English, so add its line when you use a new rule.
*/

return [
    'array' => 'حقل :attribute يجب أن يكون قائمة.',
    'boolean' => 'حقل :attribute يجب أن يكون نعم أو لا.',
    'confirmed' => 'تأكيد :attribute غير مطابق.',
    'date' => 'حقل :attribute يجب أن يكون تاريخًا صحيحًا.',
    'distinct' => 'حقل :attribute مكرر.',
    'email' => 'اكتب :attribute بشكل صحيح.',
    'enum' => 'قيمة :attribute غير صحيحة.',
    'exists' => 'قيمة :attribute غير موجودة.',
    'in' => 'قيمة :attribute غير صحيحة.',
    'integer' => 'حقل :attribute يجب أن يكون رقمًا صحيحًا.',
    'max' => [
        'array' => 'حقل :attribute يجب ألا يزيد عن :max عناصر.',
        'file' => 'حجم :attribute يجب ألا يزيد عن :max كيلوبايت.',
        'numeric' => 'حقل :attribute يجب ألا يزيد عن :max.',
        'string' => 'حقل :attribute يجب ألا يزيد عن :max حرفًا.',
    ],
    'min' => [
        'array' => 'حقل :attribute يجب أن يحتوي على :min عناصر على الأقل.',
        'file' => 'حجم :attribute يجب أن يكون :min كيلوبايت على الأقل.',
        'numeric' => 'حقل :attribute يجب أن يكون :min على الأقل.',
        'string' => 'حقل :attribute يجب أن يكون :min أحرف على الأقل.',
    ],
    'not_in' => 'قيمة :attribute غير صحيحة.',
    'numeric' => 'حقل :attribute يجب أن يكون رقمًا.',
    'password' => [
        'letters' => 'حقل :attribute يجب أن يحتوي على حرف واحد على الأقل.',
        'mixed' => 'حقل :attribute يجب أن يحتوي على حرف كبير وحرف صغير.',
        'numbers' => 'حقل :attribute يجب أن يحتوي على رقم واحد على الأقل.',
        'symbols' => 'حقل :attribute يجب أن يحتوي على رمز واحد على الأقل.',
        'uncompromised' => 'هذه القيمة ظهرت في تسريب بيانات. اختر :attribute مختلفة.',
    ],
    'regex' => 'شكل :attribute غير صحيح.',
    'required' => 'حقل :attribute مطلوب.',
    'required_with' => 'حقل :attribute مطلوب مع :values.',
    'required_without' => 'حقل :attribute مطلوب عند غياب :values.',
    'same' => 'حقل :attribute يجب أن يطابق :other.',
    'string' => 'حقل :attribute يجب أن يكون نصًا.',
    'timezone' => 'حقل :attribute يجب أن يكون منطقة زمنية صحيحة.',
    'unique' => ':attribute مستخدم من قبل.',

    'attributes' => [
        'name' => 'الاسم',
        'email' => 'البريد الإلكتروني',
        'password' => 'كلمة المرور',
        'city_name' => 'اسم المدينة',
        'device_name' => 'اسم الجهاز',
        'device_id' => 'رقم الجهاز',
        'tag' => 'رمز التحالف',
        'emblem' => 'الشعار',
        'description' => 'الوصف',
        'body' => 'نص الرسالة',
        'subject' => 'العنوان',
        'message' => 'الرسالة',
        'reason' => 'السبب',
        'details' => 'التفاصيل',
        'count' => 'العدد',
        'quantity' => 'الكمية',
        'resource' => 'المورد',
        'item_key' => 'الغرض',
    ],
];
