import 'package:flutter/material.dart';

/// Blocking screen displayed in release builds if `API_BASE_URL` is not `https://`.
/// Prevents any unencrypted API traffic from ever leaving a production build.
class InsecureApiConfigApp extends StatelessWidget {
  const InsecureApiConfigApp({super.key, required this.configuredUrl});

  final String configuredUrl;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFF0A131E),
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    color: const Color(0xFF152232),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFD9534F), width: 1.5),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.gpp_bad_outlined,
                        size: 56,
                        color: Color(0xFFFF8A80),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'تعذّر تشغيل التطبيق — اتصال غير آمن',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFFFE0B2),
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'نسخة الإنتاج تشترط عنوان خادم مشفّر يبدأ بـ https:// لحماية حسابك وبياناتك. يرجى التواصل مع المطور أو تحديث التطبيق.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.6,
                          color: Color(0xFFE0D7C6),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Release builds require an HTTPS API_BASE_URL.',
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFFF9A90),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        configuredUrl,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF9FB0C3),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
