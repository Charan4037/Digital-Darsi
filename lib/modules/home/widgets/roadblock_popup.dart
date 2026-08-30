import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../../data/models/roadblock_model.dart';

/// Shows one home-screen "roadblock" popup as a dismissible bottom sheet:
/// a full-width image card anchored to the bottom of the screen with
/// rounded top corners, a small circular close button overlapping its top
/// edge, and the whole image tappable to navigate.
///
/// Resolves once the sheet is dismissed, with `true` if the user tapped the
/// image (meaning they want to navigate — the caller should do that and
/// stop showing any further queued popups) or `false` if they closed it via
/// the X button or the dimmed backdrop (meaning the caller should show the
/// next queued popup, if any).
Future<bool> showRoadblockPopup(BuildContext context, RoadblockModel roadblock) async {
  final tapped = await showModalBottomSheet<bool>(
    context: context,
    // The Home tab lives inside its own nested Navigator (below the bottom
    // nav bar) — without this, the sheet only covers that tab's Scaffold
    // and the bottom nav bar stays visible on top of it. The root navigator
    // covers the whole screen, same as the "roadblock" reference.
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.6),
    builder: (sheetContext) => _RoadblockSheet(roadblock: roadblock),
  );
  return tapped ?? false;
}

class _RoadblockSheet extends StatelessWidget {
  final RoadblockModel roadblock;

  const _RoadblockSheet({required this.roadblock});

  @override
  Widget build(BuildContext context) {
    final sheetHeight = MediaQuery.of(context).size.height * 0.72;
    // Bottom/side only — with useRootNavigator the sheet now spans the
    // whole screen, so its lower edge must clear the system gesture bar /
    // home indicator (and any side notch in landscape). Top is left
    // unconstrained since the close button is meant to poke up above the
    // sheet's own top edge by design.
    return SafeArea(
      top: false,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            child: GestureDetector(
              onTap: () => Navigator.of(context).pop(true),
              child: SizedBox(
                width: double.infinity,
                height: sheetHeight,
                child: CachedNetworkImage(
                  imageUrl: roadblock.imageUrl!,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Container(color: Colors.white),
                  errorWidget: (_, __, ___) =>
                      Container(color: const Color(0xFFF1F5F9)),
                ),
              ),
            ),
          ),
          // Sits fully above the image with a clear gap, not overlapping its
          // top edge — the button's own footprint (~38px incl. elevation)
          // plus a 16px gap above the image.
          Positioned(
            top: -54,
            left: 0,
            right: 0,
            child: Center(
              child: _CloseButton(onTap: () => Navigator.of(context).pop(false)),
            ),
          ),
        ],
      ),
    );
  }
}

class _CloseButton extends StatelessWidget {
  final VoidCallback onTap;
  const _CloseButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 3,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.all(6),
          child: Icon(Icons.close_rounded, size: 20, color: Colors.black87),
        ),
      ),
    );
  }
}
