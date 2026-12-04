import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/api.dart';
import '../core/app.dart';
import '../widgets/common.dart';

/// Sign in with a phone number and a code sent on WhatsApp, or carry on as a
/// guest. [first] is the screen shown at first launch; otherwise it was opened
/// from the profile and closes when done.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.first = false, this.onDone});
  final bool first;
  /// Where to go once done, given this page's context; defaults to closing it.
  final void Function(BuildContext)? onDone;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final phone = TextEditingController();
  final code = TextEditingController();
  String? sentTo; // international number the code went to
  bool busy = false;
  String? error;
  int wait = 0;
  Timer? _timer;

  @override
  void dispose() {
    phone.dispose();
    code.dispose();
    _timer?.cancel();
    super.dispose();
  }

  void _done() {
    if (widget.onDone != null) {
      widget.onDone!(context);
    } else {
      Navigator.pop(context);
    }
  }

  void _guest() {
    app.onboarded = true;
    app.save();
    _done();
  }

  String _message(Res r) => switch (r.error) {
        _ when r.status == 0 => t('تعذّر الاتصال، تحقق من الإنترنت وحاول مجدداً',
            'Could not connect. Check the internet and try again'),
        'invalid phone' => t('رقم الهاتف غير صحيح', 'The phone number is not valid'),
        'login unavailable' => t(
            'تسجيل الدخول غير متاح حالياً، يمكنك المتابعة كضيف',
            'Sign-in is not available yet. You can continue as a guest'),
        'too many codes' || 'too many attempts' => t(
            'محاولات كثيرة، حاول بعد قليل', 'Too many attempts. Try again later'),
        'wrong code' => t('الرمز غير صحيح', 'The code is not correct'),
        'code expired' => t('انتهت صلاحية الرمز، اطلب رمزاً جديداً',
            'The code expired. Ask for a new one'),
        _ => t('تعذّر إرسال الرمز، حاول مجدداً', 'Could not send the code. Try again'),
      };

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    final r = await Api.sendCode(phone.text);
    if (!mounted) return;
    setState(() {
      busy = false;
      if (r.ok) {
        sentTo = r.data!['phone'];
        code.clear();
        wait = 60;
        _timer?.cancel();
        _timer = Timer.periodic(const Duration(seconds: 1), (tm) {
          if (!mounted) return tm.cancel();
          setState(() => wait--);
          if (wait <= 0) tm.cancel();
        });
      } else {
        error = _message(r);
      }
    });
  }

  Future<void> _verify() async {
    if (code.text.length != 6) return;
    setState(() {
      busy = true;
      error = null;
    });
    final r = await Api.verify(sentTo!, code.text);
    if (!mounted) return;
    if (!r.ok) {
      setState(() {
        busy = false;
        error = _message(r);
      });
      return;
    }
    await app.signIn(r.data!['token'], r.data!['phone'], r.data!['name'] ?? '');
    if (!mounted) return;
    toast(context, t('تم تسجيل الدخول', 'Signed in'));
    _done();
  }

  @override
  Widget build(BuildContext context) {
    final codeStep = sentTo != null;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: widget.first && !codeStep
          ? null
          : AppBar(
              leading: codeStep
                  ? IconButton(
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () => setState(() {
                            sentTo = null;
                            error = null;
                          }))
                  : null),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                shrinkWrap: true,
                children: [
                  Center(
                      child: Image.asset('assets/logo_full.png', width: 170)),
                  const SizedBox(height: 28),
                  Text(
                      codeStep
                          ? t('أدخل رمز التحقق', 'Enter the code')
                          : t('سجّل دخولك برقم هاتفك', 'Sign in with your phone'),
                      style: const TextStyle(
                          fontSize: 22, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text(
                      codeStep
                          ? t('أرسلنا رمزاً من 6 أرقام عبر واتساب إلى',
                              'We sent a 6-digit code on WhatsApp to')
                          : t('تابع حجوزاتك وتذاكرك من أي جهاز، وتصلك الإشعارات عند كل تحديث.',
                              'Follow your bookings and tickets on any device and get notified of every update.'),
                      style: const TextStyle(color: C.muted, height: 1.5)),
                  if (codeStep)
                    Text('+$sentTo',
                        textDirection: TextDirection.ltr,
                        textAlign: app.isAr ? TextAlign.right : TextAlign.left,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 16)),
                  const SizedBox(height: 22),
                  if (!codeStep)
                    TextField(
                      controller: phone,
                      keyboardType: TextInputType.phone,
                      textDirection: TextDirection.ltr,
                      autofocus: !widget.first,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]'))
                      ],
                      onSubmitted: (_) => _send(),
                      style: const TextStyle(fontSize: 17, letterSpacing: 1),
                      decoration: InputDecoration(
                        hintText: '07XX XXX XXXX',
                        prefixIcon: const Icon(Icons.phone_iphone_rounded),
                        labelText: t('رقم الهاتف (واتساب)', 'Phone (WhatsApp)'),
                      ),
                    )
                  else
                    TextField(
                      controller: code,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      autofocus: true,
                      maxLength: 6,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (v) {
                        if (v.length == 6) _verify();
                      },
                      style: const TextStyle(
                          fontSize: 26,
                          letterSpacing: 12,
                          fontWeight: FontWeight.w800),
                      decoration:
                          const InputDecoration(counterText: '', hintText: '------'),
                    ),
                  if (error != null) ...[
                    const SizedBox(height: 10),
                    Text(error!,
                        style: const TextStyle(
                            color: C.red, fontWeight: FontWeight.w600)),
                  ],
                  const SizedBox(height: 18),
                  PrimaryButton(
                      codeStep
                          ? t('تأكيد', 'Confirm')
                          : t('إرسال رمز التحقق', 'Send code'),
                      busy: busy,
                      onTap: codeStep ? _verify : _send),
                  if (codeStep)
                    Center(
                      child: TextButton(
                        onPressed: wait > 0 || busy ? null : _send,
                        child: Text(
                            wait > 0
                                ? t('إعادة الإرسال بعد $wait ث', 'Resend in ${wait}s')
                                : t('إعادة إرسال الرمز', 'Resend code'),
                            style: const TextStyle(
                                fontFamily: 'Almarai',
                                fontWeight: FontWeight.w700)),
                      ),
                    ),
                  if (!codeStep) ...[
                    const SizedBox(height: 8),
                    Center(
                      child: TextButton(
                        onPressed: widget.first ? _guest : () => Navigator.pop(context),
                        child: Text(
                            widget.first
                                ? t('المتابعة كضيف', 'Continue as a guest')
                                : t('ليس الآن', 'Not now'),
                            style: const TextStyle(
                                fontFamily: 'Almarai',
                                fontSize: 15,
                                color: C.navy,
                                fontWeight: FontWeight.w800)),
                      ),
                    ),
                    if (widget.first)
                      Text(
                          t('يمكنك الحجز كضيف وتسجيل الدخول لاحقاً من «حسابي»، وتنتقل حجوزاتك إلى حسابك.',
                              'You can book as a guest and sign in later from Profile; your bookings move to your account.'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: C.muted, fontSize: 12.5, height: 1.5)),
                  ],
                ]),
          ),
        ),
      ),
    );
  }
}

/// The inbox of booking updates.
class NoticesPage extends StatefulWidget {
  const NoticesPage({super.key});
  @override
  State<NoticesPage> createState() => _NoticesPageState();
}

class _NoticesPageState extends State<NoticesPage> {
  @override
  void initState() {
    super.initState();
    app.sync();
  }

  @override
  void dispose() {
    app.markNoticesRead();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('الإشعارات', 'Notifications'))),
      body: ListenableBuilder(
        listenable: app,
        builder: (context, _) => app.notices.isEmpty
            ? EmptyState(
                icon: Icons.notifications_none_rounded,
                title: t('لا توجد إشعارات', 'No notifications'),
                subtitle: t('ستصلك هنا تحديثات حجوزاتك وتذاكرك',
                    'Updates on your bookings and tickets appear here'))
            : RefreshIndicator(
                onRefresh: app.sync,
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: app.notices.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final n = app.notices[i];
                    final b = n.booking;
                    final (icon, color) = switch (n.kind) {
                      'canceled' => (Icons.cancel_outlined, C.red),
                      'ticket' => (Icons.picture_as_pdf_rounded, C.gold),
                      _ => (Icons.check_circle_outline_rounded, C.green),
                    };
                    return AppCard(
                      color: n.read ? Colors.white : C.blueSoft,
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(icon, color: color),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(n.title,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800)),
                                    Text(
                                        [
                                          if (b != null) b.title,
                                          n.bookingId,
                                        ].join(' · '),
                                        style: const TextStyle(
                                            fontSize: 13, color: C.muted)),
                                    Text(
                                        '${fmtDate(n.at)} · ${fmtTime(n.at)}',
                                        style: const TextStyle(
                                            fontSize: 12, color: C.muted)),
                                  ]),
                            ),
                          ]),
                    );
                  },
                ),
              ),
      ),
    );
  }
}
