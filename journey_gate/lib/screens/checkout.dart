import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/app.dart';
import '../main.dart';
import '../widgets/common.dart';

/// What is being paid for, whichever service it came from.
class Order {
  Order(
      {required this.type,
      required this.title,
      required this.subtitle,
      required this.date,
      required this.amount,
      required this.lines,
      this.extra = const {}});
  final String type, title, subtitle;
  final DateTime date;
  final int amount;
  final List<String> lines;
  final Map<String, dynamic> extra;
}

class PayMethod {
  const PayMethod(this.id, this.ar, this.en, this.icon, [this.noteAr, this.noteEn]);
  final String id, ar, en;
  final IconData icon;
  final String? noteAr, noteEn;
  String get name => t(ar, en);
  String? get note => noteAr == null ? null : t(noteAr!, noteEn!);
}

const _online = [
  PayMethod('card', 'بطاقة ائتمان', 'Credit card', Icons.credit_card_rounded,
      'فيزا / ماستركارد', 'Visa / Mastercard'),
  PayMethod('qi', 'كي كارد', 'QiCard', Icons.payment_rounded,
      'لحاملي بطاقة كي', 'For Qi Card holders'),
  PayMethod('zain', 'زين كاش', 'Zain Cash', Icons.phone_iphone_rounded),
  PayMethod('fib', 'المصرف العراقي الأول (FIB)', 'First Iraqi Bank (FIB)',
      Icons.account_balance_rounded),
  PayMethod('superqi', 'سوبر كي', 'Super Qi',
      Icons.account_balance_wallet_rounded,
      'ادفع من محفظة سوبر كي', 'Pay from your Super Qi wallet'),
];
const _offline = [
  PayMethod('cod', 'الدفع عند الاستلام', 'Cash on delivery',
      Icons.delivery_dining_rounded,
      'رسوم خدمة 7,000 د.ع', 'IQD 7,000 service fee'),
  PayMethod('office', 'الدفع في مكتب بوابة الرحلة', 'Pay at Journey Gate office',
      Icons.storefront_rounded,
      'ادفع قيمة الحجز في المكتب', 'Pay the fare at our office'),
  PayMethod('transfer', 'حوالة مالية', 'Money transfer',
      Icons.swap_horiz_rounded,
      'نرسل لك تفاصيل الحوالة', 'We send you the transfer details'),
];

class PaymentPage extends StatefulWidget {
  const PaymentPage({super.key, required this.order, this.steps = false});
  final Order order;
  final bool steps;
  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  PayMethod method = _online.first;
  final code = TextEditingController();
  final name = TextEditingController(text: app.userName);
  // Signed-in customers book with their verified number.
  final phone = TextEditingController(text: app.userPhone);
  int discount = 0;
  bool busy = false;

  int get fee => method.id == 'cod' ? 7000 : 0;
  int get total => widget.order.amount - discount + fee;

  @override
  void dispose() {
    code.dispose();
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    FocusScope.of(context).unfocus();
    final entered = code.text.trim().toUpperCase();
    // Codes are managed in the admin panel; offline, only the launch code works.
    final pct =
        await Api.discount(entered) ?? (entered == 'GATE10' ? 10 : 0);
    if (!mounted) return;
    setState(() => discount =
        (widget.order.amount * pct / 100 / 1000).round() * 1000);
    toast(
        context,
        pct > 0
            ? t('تم تطبيق خصم $pct%', '$pct% discount applied')
            : t('رمز الخصم غير صالح', 'Invalid discount code'));
  }

  Future<void> _pay() async {
    final n = name.text.trim(), p = phone.text.trim();
    if (n.length < 2 || p.replaceAll(RegExp(r'\D'), '').length < 10) {
      toast(
          context,
          t('أدخل اسمك ورقم هاتفك حتى نتواصل معك لتأكيد الحجز',
              'Enter your name and phone so we can confirm the booking'));
      return;
    }
    app.userName = n;
    app.userPhone = p;
    setState(() => busy = true);
    await Future.delayed(const Duration(milliseconds: 1100));
    if (!mounted) return;
    final o = widget.order;
    final r = Random.secure();
    final ref =
        'JG${List.generate(6, (_) => 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'[r.nextInt(32)]).join()}';
    final b = Booking(
        id: ref,
        type: o.type,
        title: o.title,
        subtitle: o.subtitle,
        date: o.date,
        amount: total,
        method: method.name,
        lines: o.lines,
        extra: o.extra,
        key: List.generate(
                32, (_) => r.nextInt(16).toRadixString(16))
            .join());
    app.addBooking(b);
    Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => SuccessPage(booking: b)),
        (r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    return Scaffold(
      appBar: AppBar(
          title: Text(t('الدفع', 'Payment')),
          bottom: widget.steps ? const Steps(2) : null),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        AppCard(
          color: C.navy,
          border: C.navy,
          child: Row(children: [
            const Icon(Icons.receipt_long_rounded, color: C.gold),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.title,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800)),
                    Text(o.subtitle,
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: .8),
                            fontSize: 12.5)),
                  ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.person_outline_rounded, size: 20, color: C.navy),
              const SizedBox(width: 8),
              Text(t('بيانات التواصل', 'Contact details'),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 10),
            TextField(
                controller: name,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                    hintText: t('الاسم الكامل', 'Full name'), isDense: true)),
            const SizedBox(height: 8),
            TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                textAlign: app.isAr ? TextAlign.right : TextAlign.left,
                decoration: InputDecoration(
                    hintText: t('رقم الهاتف (واتساب)', 'Phone (WhatsApp)'),
                    isDense: true)),
          ]),
        ),
        const SizedBox(height: 12),
        _group(Icons.language_rounded, t('الدفع الإلكتروني', 'Online payment'),
            _online),
        const SizedBox(height: 12),
        _group(Icons.payments_outlined, t('الدفع المباشر', 'Offline payment'),
            _offline),
        const SizedBox(height: 12),
        AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.local_offer_outlined, size: 20, color: C.gold),
              const SizedBox(width: 8),
              Text(t('رمز الخصم', 'Discount code'),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: TextField(
                    controller: code,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                        hintText: t('أدخل الرمز', 'Enter the code'),
                        isDense: true)),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                  onPressed: _apply,
                  style: OutlinedButton.styleFrom(
                      foregroundColor: C.navy,
                      side: const BorderSide(color: C.navy),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14))),
                  child: Text(t('تطبيق', 'Apply'),
                      style: const TextStyle(
                          fontFamily: 'Almarai',
                          fontWeight: FontWeight.w800))),
            ]),
          ]),
        ),
        if (discount > 0 || fee > 0) ...[
          const SizedBox(height: 12),
          AppCard(
            child: Column(children: [
              _line(t('قيمة الحجز', 'Booking amount'), money(o.amount)),
              if (discount > 0)
                _line(t('الخصم', 'Discount'), '- ${money(discount)}', C.green),
              if (fee > 0) _line(t('رسوم الخدمة', 'Service fee'), money(fee)),
            ]),
          ),
        ],
        const SizedBox(height: 14),
        Wrap(alignment: WrapAlignment.center, children: [
          Text(t('بالضغط على «ادفع الآن» توافق على ', 'By tapping Pay now you agree to the '),
              style: const TextStyle(fontSize: 12.5, color: C.muted)),
          _link(t('الشروط والأحكام', 'Terms'), '/terms/'),
          Text(t(' و', ' and '), style: const TextStyle(fontSize: 12.5, color: C.muted)),
          _link(t('سياسة الإلغاء والاسترجاع', 'Refund policy'), '/refund/'),
        ]),
      ]),
      bottomNavigationBar: TotalBar(
          total: total,
          label: t('ادفع الآن', 'Pay now'),
          busy: busy,
          onTap: _pay),
    );
  }

  Widget _link(String label, String path) => InkWell(
        onTap: () => launchUrl(Api.page(path), mode: LaunchMode.externalApplication)
            .catchError((_) => false),
        child: Text(label,
            style: const TextStyle(
                fontSize: 12.5,
                color: C.navy,
                fontWeight: FontWeight.w800,
                decoration: TextDecoration.underline)),
      );

  Widget _line(String a, String b, [Color? c]) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(a, style: const TextStyle(color: C.muted))),
          Text(b, style: TextStyle(fontWeight: FontWeight.w700, color: c)),
        ]),
      );

  Widget _group(IconData icon, String title, List<PayMethod> items) => AppCard(
        padding: EdgeInsets.zero,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            child: Row(children: [
              Icon(icon, size: 20, color: C.navy),
              const SizedBox(width: 8),
              Text(title,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800)),
            ]),
          ),
          for (final m in items) ...[
            const Divider(indent: 14, endIndent: 14),
            InkWell(
              onTap: () => setState(() => method = m),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  Icon(
                      method.id == m.id
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: method.id == m.id ? C.navy : C.line),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(m.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 14)),
                          if (m.note != null)
                            Text(m.note!,
                                style: const TextStyle(
                                    fontSize: 12, color: C.muted)),
                        ]),
                  ),
                  Container(
                    width: 40,
                    height: 30,
                    decoration: BoxDecoration(
                        color: method.id == m.id ? C.goldSoft : C.bg,
                        borderRadius: BorderRadius.circular(8)),
                    child: Icon(m.icon, size: 18, color: C.navy),
                  ),
                ]),
              ),
            ),
          ],
        ]),
      );
}

// ------------------------------------------------------------------- success

String bookingMessage(Booking b) => [
      t('طلب حجز من تطبيق بوابة الرحلة', 'Booking request from Journey Gate app'),
      '${t('رقم المرجع', 'Reference')}: ${b.id}',
      b.title,
      b.subtitle,
      ...b.lines,
      '${t('المبلغ', 'Amount')}: ${money(b.amount)}',
      '${t('طريقة الدفع', 'Payment method')}: ${b.method}',
      if (app.userName.isNotEmpty) '${t('الاسم', 'Name')}: ${app.userName}',
      if (app.userPhone.isNotEmpty) '${t('الهاتف', 'Phone')}: ${app.userPhone}',
    ].join('\n');

Future<void> sendWhatsApp(BuildContext context, String text) async {
  final uri = Uri.parse(
      'https://wa.me/${AppConfig.whatsapp}?text=${Uri.encodeComponent(text)}');
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication)
      .catchError((_) => false);
  if (!ok && context.mounted) {
    toast(context, t('تعذّر فتح واتساب', 'Could not open WhatsApp'));
  }
}

class SuccessPage extends StatelessWidget {
  const SuccessPage({super.key, required this.booking});
  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            const Spacer(),
            Container(
              width: 96,
              height: 96,
              decoration: const BoxDecoration(
                  shape: BoxShape.circle, color: Color(0xFFE6F3EC)),
              child: const Icon(Icons.check_rounded, size: 56, color: C.green),
            ),
            const SizedBox(height: 20),
            Text(t('تم استلام طلب الحجز', 'Booking request received'),
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(
                t('سيتواصل معك فريق بوابة الرحلة لإتمام الدفع وإصدار الحجز.',
                    'The Journey Gate team will contact you to complete payment and issue the booking.'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: C.muted, height: 1.6)),
            const SizedBox(height: 22),
            AppCard(
              color: C.bg,
              border: Colors.transparent,
              child: Column(children: [
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: b.id));
                    toast(context, t('تم نسخ رقم المرجع', 'Reference copied'));
                  },
                  child: Row(children: [
                    Expanded(
                        child: Text(t('رقم المرجع', 'Reference'),
                            style: const TextStyle(color: C.muted))),
                    Text(b.id,
                        style: const TextStyle(
                            fontSize: 18,
                            letterSpacing: 1.5,
                            fontWeight: FontWeight.w800,
                            color: C.navy)),
                    const SizedBox(width: 6),
                    const Icon(Icons.copy_rounded, size: 16, color: C.muted),
                  ]),
                ),
                const Divider(height: 22),
                _row(t('الحجز', 'Booking'), b.title),
                _row(t('المبلغ', 'Amount'), money(b.amount)),
                _row(t('طريقة الدفع', 'Payment method'), b.method),
              ]),
            ),
            const Spacer(),
            PrimaryButton(t('إرسال الطلب عبر واتساب', 'Send request on WhatsApp'),
                icon: Icons.chat_rounded,
                gold: true,
                onTap: () => sendWhatsApp(context, bookingMessage(b))),
            const SizedBox(height: 10),
            PrimaryButton(t('عرض رحلاتي', 'View my trips'), onTap: () {
              shellTab.value = 1;
              Navigator.popUntil(context, (r) => r.isFirst);
            }),
          ]),
        ),
      ),
    );
  }

  Widget _row(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Text(a, style: const TextStyle(color: C.muted)),
          const SizedBox(width: 16),
          Expanded(
              child: Text(b,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      );
}
