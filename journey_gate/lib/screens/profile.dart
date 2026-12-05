import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/app.dart';
import '../widgets/common.dart';
import 'auth.dart';
import 'checkout.dart';
import 'flights.dart';
import 'support.dart';

void showSupport(BuildContext context) {
  Future<void> open(String url) async {
    final ok = await launchUrl(Uri.parse(url),
            mode: LaunchMode.externalApplication)
        .catchError((_) => false);
    if (!ok && context.mounted) {
      toast(context, t('تعذّر فتح الرابط', 'Could not open the link'));
    }
  }

  showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('الدعم والمساعدة', 'Support'),
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
              Text(t('فريقنا جاهز لمساعدتك في أي وقت', 'Our team is ready to help'),
                  style: const TextStyle(color: C.muted)),
              const SizedBox(height: 12),
              for (final x in [
                (Icons.support_agent_rounded, t('دردشة مباشرة', 'Live chat'),
                    app.supportUnread > 0
                        ? t('${app.supportUnread} رد جديد', '${app.supportUnread} new')
                        : t('داخل التطبيق', 'In the app'), () {
                  Navigator.pop(context);
                  Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const SupportChatPage()));
                }),
                (Icons.chat_rounded, t('واتساب', 'WhatsApp'),
                    '+${AppConfig.whatsapp}', () {
                  sendWhatsApp(context, t('مرحباً، أحتاج مساعدة', 'Hello, I need help'));
                }),
                (Icons.call_rounded, t('اتصال هاتفي', 'Phone call'),
                    AppConfig.phone, () => open('tel:${AppConfig.phone}')),
                (Icons.mail_rounded, t('البريد الإلكتروني', 'Email'),
                    AppConfig.email, () => open('mailto:${AppConfig.email}')),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: AppCard(
                    onTap: x.$4,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    child: Row(children: [
                      Icon(x.$1, color: C.gold),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Text(x.$2,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800))),
                      Text(x.$3,
                          textDirection: TextDirection.ltr,
                          style:
                              const TextStyle(color: C.muted, fontSize: 13)),
                    ]),
                  ),
                ),
            ]),
      ),
    ),
  );
}

/// Opens a page of the website (terms, privacy, refunds) in the browser.
Future<void> openPage(BuildContext context, String path) async {
  final ok = await launchUrl(Api.page(path), mode: LaunchMode.externalApplication)
      .catchError((_) => false);
  if (!ok && context.mounted) {
    toast(context, t('تعذّر فتح الصفحة', 'Could not open the page'));
  }
}

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});

  void _editProfile(BuildContext context) {
    final name = TextEditingController(text: app.userName);
    final phone = TextEditingController(text: app.userPhone);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
            18, 0, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('بياناتي', 'My details'),
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              TextField(
                  controller: name,
                  decoration: InputDecoration(
                      labelText: t('الاسم الكامل', 'Full name'))),
              const SizedBox(height: 12),
              TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                      labelText: t('رقم الهاتف', 'Phone number'),
                      hintText: '07xx xxx xxxx')),
              const SizedBox(height: 18),
              PrimaryButton(t('حفظ', 'Save'), onTap: () {
                app.userName = name.text.trim();
                app.userPhone = phone.text.trim();
                app.save();
                if (app.signedIn) Api.saveName(app.userName);
                Navigator.pop(context);
              }),
            ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => ListView(padding: EdgeInsets.zero, children: [
        Container(
          padding: EdgeInsets.fromLTRB(18, top + 22, 18, 26),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [C.navyDark, C.navy]),
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
          ),
          child: Row(children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: .12),
                  border: Border.all(color: C.gold, width: 1.5)),
              child: const Icon(Icons.person_rounded,
                  color: Colors.white, size: 32),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        app.userName.isEmpty
                            ? t('أهلاً بك في بوابة الرحلة', 'Welcome to Journey Gate')
                            : app.userName,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800)),
                    Row(children: [
                      Flexible(
                        child: Text(
                            app.signedIn
                                ? '+${app.accountPhone}'
                                : app.userPhone.isEmpty
                                    ? t('أضف بياناتك لتسريع الحجز',
                                        'Add your details for faster booking')
                                    : app.userPhone,
                            textDirection:
                                app.signedIn ? TextDirection.ltr : null,
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: .8),
                                fontSize: 13)),
                      ),
                      if (app.signedIn) ...[
                        const SizedBox(width: 5),
                        const Icon(Icons.verified_rounded,
                            size: 15, color: C.gold),
                      ],
                    ]),
                  ]),
            ),
            IconButton(
                onPressed: () => _editProfile(context),
                icon: const Icon(Icons.edit_rounded, color: C.gold)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            if (!app.signedIn) ...[
              AppCard(
                color: C.goldSoft,
                border: C.goldSoft,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t('أنت تتصفح كضيف', 'You are browsing as a guest'),
                          style: const TextStyle(
                              fontSize: 15.5, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text(
                          t('سجّل دخولك برقم هاتفك لتصلك حجوزاتك وتذاكرك على أي جهاز.',
                              'Sign in with your phone to get your bookings and tickets on any device.'),
                          style:
                              const TextStyle(color: C.muted, fontSize: 13)),
                      const SizedBox(height: 12),
                      PrimaryButton(t('تسجيل الدخول', 'Sign in'),
                          icon: Icons.login_rounded,
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const LoginPage()))),
                    ]),
              ),
              const SizedBox(height: 12),
            ],
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                _tile(Icons.notifications_none_rounded,
                    t('الإشعارات', 'Notifications'),
                    trailing: app.unread > 0 ? '${app.unread}' : null,
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const NoticesPage()))),
                const Divider(indent: 56),
                _tile(Icons.groups_rounded,
                    t('المسافرون المحفوظون', 'Saved travelers'),
                    trailing: '${app.travelers.length}',
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const SavedTravelersPage()))),
                const Divider(indent: 56),
                _tile(Icons.translate_rounded, t('اللغة', 'Language'),
                    trailing: app.isAr ? 'العربية' : 'English',
                    onTap: () => app.setLang(!app.isAr)),
                const Divider(indent: 56),
                _tile(Icons.payments_rounded, t('العملة', 'Currency'),
                    trailing: t('دينار عراقي', 'Iraqi Dinar')),
              ]),
            ),
            const SizedBox(height: 12),
            AppCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                _tile(Icons.headset_mic_rounded,
                    t('الدعم والمساعدة', 'Support'),
                    trailing: app.supportUnread > 0 ? t('${app.supportUnread} رد جديد', '${app.supportUnread} new') : null,
                    onTap: () => showSupport(context)),
                const Divider(indent: 56),
                _tile(Icons.gavel_rounded, t('الشروط والأحكام', 'Terms of use'),
                    onTap: () => openPage(context, '/terms/')),
                const Divider(indent: 56),
                _tile(Icons.privacy_tip_outlined, t('سياسة الخصوصية', 'Privacy policy'),
                    onTap: () => openPage(context, '/privacy/')),
                const Divider(indent: 56),
                _tile(Icons.currency_exchange_rounded,
                    t('الإلغاء والاسترجاع', 'Cancellation & refunds'),
                    onTap: () => openPage(context, '/refund/')),
                const Divider(indent: 56),
                _tile(Icons.info_outline_rounded,
                    t('عن بوابة الرحلة', 'About Journey Gate'),
                    onTap: () => showAboutDialog(
                          context: context,
                          applicationName: t('بوابة الرحلة', 'Journey Gate'),
                          applicationVersion: AppConfig.version,
                          applicationIcon: Image.asset('assets/logo_mark.png',
                              width: 48),
                          children: [
                            Text(t('عالمك، بوابتك للسفر',
                                'Your world, your gateway to travel'))
                          ],
                        )),
                if (app.signedIn) ...[
                  const Divider(indent: 56),
                  _tile(Icons.logout_rounded, t('تسجيل الخروج', 'Sign out'),
                      onTap: () async {
                    final ok = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                              title: Text(t('تسجيل الخروج؟', 'Sign out?')),
                              content: Text(t(
                                  'تبقى حجوزاتك محفوظة في حسابك وتعود عند تسجيل الدخول.',
                                  'Your bookings stay in your account and come back when you sign in.')),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(c, false),
                                    child: Text(t('إلغاء', 'Cancel'))),
                                TextButton(
                                    onPressed: () => Navigator.pop(c, true),
                                    child: Text(t('خروج', 'Sign out'),
                                        style: const TextStyle(color: C.red))),
                              ],
                            ));
                    if (ok == true) await app.signOut();
                  }),
                ],
              ]),
            ),
            const SizedBox(height: 26),
            Opacity(
                opacity: .9,
                child: Image.asset('assets/logo_wide.png', width: 190)),
            const SizedBox(height: 8),
            Text('${t('الإصدار', 'Version')} ${AppConfig.version}',
                style: const TextStyle(color: C.muted, fontSize: 12)),
          ]),
        ),
      ]),
    );
  }

  Widget _tile(IconData icon, String title,
          {String? trailing, VoidCallback? onTap}) =>
      ListTile(
        onTap: onTap,
        leading: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
              color: C.blueSoft, borderRadius: BorderRadius.circular(11)),
          child: Icon(icon, size: 20, color: C.navy),
        ),
        title: Text(title,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (trailing != null)
            Text(trailing,
                style: const TextStyle(color: C.muted, fontSize: 13)),
          if (onTap != null)
            const Icon(Icons.chevron_right_rounded, color: C.muted),
        ]),
      );
}

class SavedTravelersPage extends StatelessWidget {
  const SavedTravelersPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar:
          AppBar(title: Text(t('المسافرون المحفوظون', 'Saved travelers'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => editTraveler(context),
        backgroundColor: C.navy,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(t('إضافة مسافر', 'Add traveler'),
            style: const TextStyle(
                fontFamily: 'Almarai', fontWeight: FontWeight.w700)),
      ),
      body: ListenableBuilder(
        listenable: app,
        builder: (context, _) => app.travelers.isEmpty
            ? EmptyState(
                icon: Icons.person_search_rounded,
                title: t('لا يوجد مسافرون محفوظون', 'No saved travelers yet'),
                subtitle: t('احفظ بيانات المسافرين لتحجز بسرعة',
                    'Save traveler details to book faster'))
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                itemCount: app.travelers.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final tr = app.travelers[i];
                  return AppCard(
                    padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 0, 6),
                    child: Row(children: [
                      const Icon(Icons.person_rounded, color: C.blue),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800)),
                              Text(
                                  '${tr.typeLabel} · ${t('جواز', 'Passport')}: ${tr.passport}',
                                  style: const TextStyle(
                                      fontSize: 12, color: C.muted)),
                              if (tr.expiry != null)
                                Text(
                                    tr.expired
                                        ? t('⚠️ الجواز منتهي الصلاحية', '⚠️ Passport expired')
                                        : !tr.validFor(DateTime.now())
                                            ? t('⚠️ ينتهي الجواز ${fmtShort(tr.expiry!)}/${tr.expiry!.year}، أقل من 6 أشهر',
                                                '⚠️ Passport expires ${fmtShort(tr.expiry!)}/${tr.expiry!.year}, under 6 months')
                                            : t('صالح حتى ${fmtShort(tr.expiry!)}/${tr.expiry!.year}',
                                                'Valid until ${fmtShort(tr.expiry!)}/${tr.expiry!.year}'),
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: tr.validFor(DateTime.now()) ? C.green : C.red)),
                            ]),
                      ),
                      IconButton(
                          onPressed: () => editTraveler(context, tr),
                          icon: const Icon(Icons.edit_outlined, size: 20)),
                      IconButton(
                          onPressed: () {
                            app.deleteTraveler(tr);
                          },
                          icon: const Icon(Icons.delete_outline_rounded,
                              size: 20, color: C.red)),
                    ]),
                  );
                },
              ),
      ),
    );
  }
}
