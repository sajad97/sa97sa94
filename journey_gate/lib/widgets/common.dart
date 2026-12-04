import 'package:flutter/material.dart';

import '../core/app.dart';

class AppCard extends StatelessWidget {
  const AppCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(14),
      this.onTap,
      this.color = Colors.white,
      this.border});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color color;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: border ?? C.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
          onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton(this.label,
      {super.key, this.onTap, this.icon, this.busy = false, this.gold = false});
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool busy, gold;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: FilledButton(
        onPressed: busy ? null : onTap,
        style: FilledButton.styleFrom(
          backgroundColor: gold ? C.gold : C.navy,
          disabledBackgroundColor: C.line,
          disabledForegroundColor: C.muted,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(
              fontFamily: 'Almarai', fontSize: 16, fontWeight: FontWeight.w700),
        ),
        child: busy
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                    strokeWidth: 2.4, color: C.navy))
            : Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
                Text(label),
              ]),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
      child: Row(children: [
        Container(
            width: 4,
            height: 18,
            decoration: BoxDecoration(
                color: C.gold, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 8),
        Expanded(
            child: Text(title,
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w800))),
        if (action != null)
          GestureDetector(
            onTap: onAction,
            child: Text(action!,
                style: const TextStyle(
                    color: C.blue, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
      ]),
    );
  }
}

/// A tappable form row: icon, small label, value.
class FieldTile extends StatelessWidget {
  const FieldTile(
      {super.key,
      required this.icon,
      required this.label,
      this.value,
      this.onTap});
  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final has = value != null && value!.isNotEmpty;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
                color: C.blueSoft, borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, size: 20, color: C.navy),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (has)
                    Text(label,
                        style: const TextStyle(fontSize: 11.5, color: C.muted)),
                  Text(has ? value! : label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: has ? FontWeight.w700 : FontWeight.w500,
                          color: has ? C.ink : C.muted)),
                ]),
          ),
        ]),
      ),
    );
  }
}

/// Travellers › Review › Payment progress strip.
class Steps extends StatelessWidget implements PreferredSizeWidget {
  const Steps(this.current, {super.key});
  final int current;

  @override
  Size get preferredSize => const Size.fromHeight(46);

  @override
  Widget build(BuildContext context) {
    final labels = [
      t('المسافرون', 'Travellers'),
      t('المراجعة', 'Review'),
      t('الدفع', 'Payment')
    ];
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: C.line))),
      child: Row(children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0)
            Expanded(
                child: Container(
                    height: 2,
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    color: i <= current ? C.gold : C.line)),
          CircleAvatar(
            radius: 11,
            backgroundColor: i <= current ? C.navy : C.line,
            child: i < current
                ? const Icon(Icons.check, size: 14, color: Colors.white)
                : Text('${i + 1}',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: i <= current ? Colors.white : C.muted)),
          ),
          const SizedBox(width: 6),
          Text(labels[i],
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: i == current ? FontWeight.w800 : FontWeight.w500,
                  color: i <= current ? C.navy : C.muted)),
        ]
      ]),
    );
  }
}

/// Bottom bar with a total on one side and an action on the other.
class TotalBar extends StatelessWidget {
  const TotalBar(
      {super.key,
      required this.total,
      required this.label,
      this.onTap,
      this.busy = false});
  final int total;
  final String label;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
          16, 12, 16, 12 + MediaQuery.of(context).padding.bottom),
      decoration: const BoxDecoration(
          color: Colors.white, border: Border(top: BorderSide(color: C.line))),
      child: Row(children: [
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(t('السعر الإجمالي', 'Total price'),
                    style: const TextStyle(fontSize: 12, color: C.muted)),
                Text(money(total),
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w800)),
              ]),
        ),
        SizedBox(
            width: 150,
            child: PrimaryButton(label, onTap: onTap, busy: busy)),
      ]),
    );
  }
}

/// Header shown at the top of bottom sheets and pickers.
class SheetHeader extends StatelessWidget {
  const SheetHeader(this.title, {super.key});
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(18, 6, 6, 6),
      child: Row(children: [
        Expanded(
            child: Text(title,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w800))),
        IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded)),
      ]),
    );
  }
}

class Counter extends StatelessWidget {
  const Counter(
      {super.key,
      required this.title,
      required this.subtitle,
      required this.value,
      required this.onChanged,
      this.min = 0,
      this.max = 9});
  final String title, subtitle;
  final int value, min, max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData i, bool on, VoidCallback f) => InkResponse(
          onTap: on ? f : null,
          radius: 24,
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? C.blueSoft : C.bg,
                border: Border.all(color: on ? C.blue : C.line)),
            child: Icon(i, size: 18, color: on ? C.navy : C.line),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
                Text(subtitle,
                    style: const TextStyle(fontSize: 12, color: C.muted)),
              ]),
        ),
        btn(Icons.remove, value > min, () => onChanged(value - 1)),
        SizedBox(
            width: 40,
            child: Text('$value',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w800))),
        btn(Icons.add, value < max, () => onChanged(value + 1)),
      ]),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(
      {super.key,
      required this.icon,
      required this.title,
      this.subtitle,
      this.action,
      this.onAction});
  final IconData icon;
  final String title;
  final String? subtitle, action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 120,
            height: 120,
            decoration: const BoxDecoration(
                shape: BoxShape.circle, color: C.blueSoft),
            child: Icon(icon, size: 54, color: C.blue),
          ),
          const SizedBox(height: 18),
          Text(title,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(subtitle!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: C.muted, height: 1.5)),
          ],
          if (action != null) ...[
            const SizedBox(height: 18),
            SizedBox(
                width: 200, child: PrimaryButton(action!, onTap: onAction)),
          ],
        ]),
      ),
    );
  }
}

/// Grey placeholder block used while results load.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.count = 5});
  final int count;
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget bar(double w, double h) => Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
            color: C.line, borderRadius: BorderRadius.circular(8)));
    return FadeTransition(
      opacity: Tween(begin: 0.45, end: 1.0).animate(_c),
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        physics: const NeverScrollableScrollPhysics(),
        itemCount: widget.count,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, _) => AppCard(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  bar(28, 28),
                  const SizedBox(width: 10),
                  bar(120, 12)
                ]),
                const SizedBox(height: 16),
                Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [bar(70, 22), bar(90, 8), bar(70, 22)]),
                const SizedBox(height: 16),
                Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: bar(110, 18)),
              ]),
        ),
      ),
    );
  }
}

/// Row of selectable pill buttons.
class Pills extends StatelessWidget {
  const Pills(
      {super.key,
      required this.labels,
      required this.selected,
      required this.onSelect});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (var i = 0; i < labels.length; i++)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: GestureDetector(
              onTap: () => onSelect(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                decoration: BoxDecoration(
                    color: i == selected ? C.navy : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border:
                        Border.all(color: i == selected ? C.navy : C.line)),
                child: Text(labels[i],
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: i == selected ? Colors.white : C.ink)),
              ),
            ),
          )
      ]),
    );
  }
}

/// Pointed-arch outlines, echoing the gate in the logo.
class ArchPainter extends CustomPainter {
  const ArchPainter({this.color = Colors.white, this.opacity = 0.07});
  final Color color;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..color = color.withValues(alpha: opacity);
    void arch(double cx, double w, double top) {
      final l = cx - w / 2, r = cx + w / 2, b = size.height + 20;
      final shoulder = top + w * 0.55;
      canvas.drawPath(
          Path()
            ..moveTo(l, b)
            ..lineTo(l, shoulder)
            ..quadraticBezierTo(l, top + w * 0.12, cx, top)
            ..quadraticBezierTo(r, top + w * 0.12, r, shoulder)
            ..lineTo(r, b),
          p);
    }

    final w = size.width;
    arch(w * 0.12, 150, 10);
    arch(w * 0.12, 100, 46);
    arch(w * 0.9, 190, 30);
    arch(w * 0.9, 130, 74);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
        content: Text(msg, style: const TextStyle(fontFamily: 'Almarai')),
        behavior: SnackBarBehavior.floating,
        backgroundColor: C.navyDark));
}
