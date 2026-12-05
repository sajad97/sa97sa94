import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/app.dart';
import '../widgets/common.dart';
import 'checkout.dart';

/// Live chat with the agency's team. Messages go to the admin panel (and
/// Telegram); replies show here and as a notification when the app is away.
class SupportChatPage extends StatefulWidget {
  const SupportChatPage({super.key, this.about});

  /// Text to start the message with, e.g. a booking reference.
  final String? about;
  @override
  State<SupportChatPage> createState() => _SupportChatPageState();
}

class _Msg {
  _Msg(this.id, this.mine, this.text, this.at, this.staff);
  final int id;
  final bool mine;
  final String text, staff;
  final DateTime at;
  bool failed = false;
}

class _SupportChatPageState extends State<SupportChatPage> {
  final input = TextEditingController();
  final scroll = ScrollController();
  final msgs = <_Msg>[];
  Timer? _poll;
  bool loading = true, sending = false;

  int get _last => msgs.where((m) => m.id > 0).fold(0, (a, m) => m.id > a ? m.id : a);

  @override
  void initState() {
    super.initState();
    app.ensureChat();
    if (widget.about != null) input.text = widget.about!;
    _load();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void _add(List list) {
    for (final m in list) {
      if (msgs.any((x) => x.id == m['id'])) continue;
      msgs.add(_Msg(m['id'], m['sender'] == 'customer', m['text'],
          DateTime.parse(m['at']).toLocal(), m['staff_name'] ?? ''));
    }
  }

  Future<void> _load() async {
    final r = await Api.support(after: _last);
    if (!mounted) return;
    final before = msgs.length;
    if (r.ok) _add(r.data!['messages'] as List);
    if (app.supportUnread != 0) {
      app.supportUnread = 0;
      app.save();
    }
    setState(() => loading = false);
    if (msgs.length != before) _bottom();
  }

  void _bottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) {
          scroll.animateTo(scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      });

  Future<void> _send([_Msg? retry]) async {
    final text = retry?.text ?? input.text.trim();
    if (text.isEmpty || sending) return;
    setState(() {
      sending = true;
      if (retry != null) {
        msgs.remove(retry);
      } else {
        input.clear();
      }
    });
    final pending = _Msg(0, true, text, DateTime.now(), '');
    setState(() => msgs.add(pending));
    _bottom();
    final r = await Api.sendSupport(text, _last);
    if (!mounted) return;
    setState(() {
      sending = false;
      if (r.ok) {
        msgs.remove(pending);
        _add(r.data!['messages'] as List);
      } else {
        pending.failed = true;
        toast(
            context,
            r.status == 429
                ? t('رسائل كثيرة، انتظر قليلاً', 'Too many messages, wait a little')
                : t('لم تُرسل الرسالة، اضغط عليها لإعادة المحاولة',
                    'Not sent. Tap the message to try again'));
      }
    });
    _bottom();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(color: C.blueSoft, shape: BoxShape.circle),
            child: const Icon(Icons.support_agent_rounded, color: C.navy, size: 20),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('الدعم المباشر', 'Live support')),
            Text(t('نرد عادةً خلال دقائق', 'We usually reply within minutes'),
                style: const TextStyle(
                    fontSize: 12, color: C.muted, fontWeight: FontWeight.w400)),
          ]),
        ]),
        actions: [
          IconButton(
              tooltip: t('واتساب', 'WhatsApp'),
              onPressed: () => sendWhatsApp(context, t('مرحباً، أحتاج مساعدة', 'Hello, I need help')),
              icon: const Icon(Icons.chat_rounded, color: C.gold)),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  controller: scroll,
                  padding: const EdgeInsets.all(16),
                  children: [
                    AppCard(
                      color: C.goldSoft,
                      border: C.goldSoft,
                      child: Text(
                          t('أهلاً بك 👋 اكتب سؤالك هنا وسيرد عليك أحد موظفينا. إذا كان بخصوص حجز، اذكر رقم الحجز (يبدأ بـ JG).',
                              'Welcome 👋 Write your question and one of our team will reply. For a booking, include its reference (starts with JG).'),
                          style: const TextStyle(fontSize: 13.5, height: 1.6)),
                    ),
                    const SizedBox(height: 12),
                    for (final m in msgs) _bubble(m),
                  ],
                ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            decoration: const BoxDecoration(
                color: Colors.white, border: Border(top: BorderSide(color: C.line))),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: input,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 2000,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                      counterText: '',
                      hintText: t('اكتب رسالتك…', 'Type your message…')),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: sending ? null : _send,
                style: IconButton.styleFrom(
                    backgroundColor: C.navy, fixedSize: const Size(48, 48)),
                icon: const Icon(Icons.send_rounded, color: Colors.white),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _bubble(_Msg m) {
    final align = m.mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart;
    return Align(
      alignment: align,
      child: GestureDetector(
        onTap: m.failed ? () => _send(m) : null,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .78),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: BoxDecoration(
            color: m.mine ? C.navy : Colors.white,
            border: Border.all(color: m.failed ? C.red : (m.mine ? C.navy : C.line)),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (!m.mine && m.staff.isNotEmpty)
              Text(m.staff,
                  style: const TextStyle(
                      fontSize: 12, color: C.gold, fontWeight: FontWeight.w800)),
            Text(m.text,
                style: TextStyle(color: m.mine ? Colors.white : C.ink, height: 1.5)),
            const SizedBox(height: 2),
            Text(
                m.failed
                    ? t('لم تُرسل · اضغط للإعادة', 'Not sent · tap to retry')
                    : m.id == 0
                        ? t('جارٍ الإرسال…', 'Sending…')
                        : fmtTime(m.at),
                style: TextStyle(
                    fontSize: 11,
                    color: m.failed
                        ? (m.mine ? const Color(0xFFFFC9C4) : C.red)
                        : (m.mine ? Colors.white70 : C.muted))),
          ]),
        ),
      ),
    );
  }
}
