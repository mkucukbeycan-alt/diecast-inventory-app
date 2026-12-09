// Shared presentation pieces for the Pit Lane look: section cards,
// specification rows, financial summary tiles and the model photo panel.
// They only show values handed to them; no data or maths lives here.
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'net_photo.dart';
import 'theme.dart';

/// Scale as shown on screen: "1-64" is stored, "1:64" is shown.
/// "- 1/64 -" and "1/64" also become "1:64"; anything else is left as is.
String scaleText(String s) {
  final m = RegExp(r'(\d+)\s*[-/:]\s*(\d+)').firstMatch(s);
  if (m == null) return s;
  final rest = s.replaceRange(m.start, m.end, '');
  if (!RegExp(r'^[\s\-]*$').hasMatch(rest)) return s;
  return '${m[1]}:${m[2]}';
}

/// Screens at least this wide get side-by-side layouts.
const wideBreakpoint = 760.0;

/// Graphite panel with a small red tick and a condensed heading.
class SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;
  final String? subtitle;
  final EdgeInsetsGeometry padding;
  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.subtitle,
    this.padding = const EdgeInsets.fromLTRB(16, 14, 16, 16),
  });

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: PL.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: PL.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(width: 3, height: 16, color: PL.red),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title.toUpperCase(),
                style: PL.heading(18).copyWith(letterSpacing: 1.2),
              ),
            ),
            ?trailing,
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: const TextStyle(fontSize: 12, color: PL.muted),
          ),
        ],
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

/// Label on the left, value on the right; values can be selected and copied.
class SpecRow extends StatelessWidget {
  final String label;
  final String value;
  final bool muted;
  final Color? valueColor;
  final double labelWidth;
  const SpecRow(
    this.label,
    this.value, {
    super.key,
    this.muted = false,
    this.valueColor,
    this.labelWidth = 118,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 7),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: PL.border, width: .6)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: labelWidth,
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: PL.muted, height: 1.35),
          ),
        ),
        Expanded(
          child: SelectableText(
            value,
            style: TextStyle(
              fontSize: 14,
              height: 1.35,
              color: valueColor ?? (muted ? PL.muted : PL.text),
              fontStyle: muted ? FontStyle.italic : FontStyle.normal,
            ),
          ),
        ),
      ],
    ),
  );
}

/// One headline figure: small caps label, large value, one line of context.
class FinanceTile extends StatelessWidget {
  final String label;
  final String value;
  final String? sub;
  final Color accent;
  const FinanceTile({
    super.key,
    required this.label,
    required this.value,
    this.sub,
    this.accent = PL.muted,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
    decoration: BoxDecoration(
      color: PL.surface2,
      borderRadius: BorderRadius.circular(10),
      border: Border(
        top: BorderSide(color: accent, width: 2),
        left: const BorderSide(color: PL.border),
        right: const BorderSide(color: PL.border),
        bottom: const BorderSide(color: PL.border),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            fontSize: 10.5,
            letterSpacing: .8,
            color: PL.muted,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: PL.display(26, weight: FontWeight.w700)),
        ),
        if (sub != null) ...[
          const SizedBox(height: 4),
          Text(
            sub!,
            style: const TextStyle(fontSize: 11.5, color: PL.muted),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    ),
  );
}

/// Lays [children] out in rows of [perRow] equal-width cells.
class TileGrid extends StatelessWidget {
  final List<Widget> children;
  final int perRow;
  final double gap;
  const TileGrid({
    super.key,
    required this.children,
    required this.perRow,
    this.gap = 10,
  });

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += perRow) {
      final cells = <Widget>[];
      for (var j = 0; j < perRow; j++) {
        if (j > 0) cells.add(SizedBox(width: gap));
        cells.add(
          Expanded(
            child: i + j < children.length
                ? children[i + j]
                : const SizedBox.shrink(),
          ),
        );
      }
      if (rows.isNotEmpty) rows.add(SizedBox(height: gap));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: cells,
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

/// The model's photo, whole (never cropped), on a graphite panel. Tapping
/// it calls [onOpen]; models without a photo get a neutral placeholder.
class ModelPhotoPanel extends StatelessWidget {
  final Item item;
  final double height;
  final VoidCallback? onOpen;
  const ModelPhotoPanel({
    super.key,
    required this.item,
    required this.height,
    this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final url = item.imgUrl.isNotEmpty ? item.imgUrl : item.thumbUrl;
    final empty = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        CarArt(width: 200, color: PL.muted.withValues(alpha: .35)),
        const SizedBox(height: 10),
        const Text(
          'No photo yet',
          style: TextStyle(color: PL.muted, fontSize: 13),
        ),
      ],
    );
    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: PL.surface2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PL.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: url.isEmpty
          ? empty
          : Stack(
              fit: StackFit.expand,
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: NetPhoto(
                    imageUrl: url,
                    fit: BoxFit.contain,
                    placeholder: (_, _) => const Center(
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                    errorWidget: (_, _, _) => const Center(
                      child: Icon(Icons.broken_image_outlined, color: PL.muted),
                    ),
                  ),
                ),
                if (onOpen != null)
                  Material(
                    type: MaterialType.transparency,
                    child: InkWell(onTap: onOpen),
                  ),
                if (onOpen != null)
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: PL.bg.withValues(alpha: .75),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: PL.border),
                        ),
                        child: const Icon(
                          Icons.zoom_out_map,
                          size: 18,
                          color: PL.text,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
