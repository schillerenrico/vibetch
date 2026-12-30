import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Kurze Meldung über den Reglern unten, gezeigt über `ScaffoldMessenger`.
/// Gleitet wie in Vibify sichtbar hinein und hinaus; die [SnackBar] von Flutter
/// blendet dafür zu kurz.
class Toast extends SnackBar {
  final String message;
  final bool isError;

  /// Abstand zum Rand, damit die Bedienung frei bleibt.
  final EdgeInsets inset;
  Toast(
    this.message, {
    super.key,
    this.isError = false,
    this.inset = const EdgeInsets.fromLTRB(16, 8, 16, 60),
    super.animation,
  }) : super(content: Text(message));

  /// So verbindet Flutter die Meldung mit dem Ein- und Ausblenden.
  @override
  SnackBar withAnimation(Animation<double> newAnimation, {Key? fallbackKey}) =>
      Toast(
        message,
        key: key ?? fallbackKey,
        isError: isError,
        inset: inset,
        animation: newAnimation,
      );

  @override
  State<SnackBar> createState() => _ToastState();
}

class _ToastState extends State<SnackBar> {
  late final _curve = CurvedAnimation(
    parent: widget.animation!,
    curve: Curves.easeOutCubic,
  );
  late final _offset = Tween(
    begin: const Offset(0, 0.6),
    end: Offset.zero,
  ).animate(_curve);

  @override
  void dispose() {
    _curve.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final toast = widget as Toast;
    return FadeTransition(
      opacity: _curve,
      child: SlideTransition(
        position: _offset,
        child: Padding(
          padding: toast.inset,
          child: Center(
            heightFactor: 1,
            child: Dismissible(
              key: const ValueKey('toast'),
              direction: DismissDirection.down,
              resizeDuration: null,
              onDismissed: (_) => ScaffoldMessenger.of(context)
                  .removeCurrentSnackBar(reason: SnackBarClosedReason.swipe),
              child: Semantics(
                container: true,
                liveRegion: true,
                child: _card(toast.message, isError: toast.isError),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(String message, {required bool isError}) => Material(
    color: isError ? Palette.toastError : Palette.toast,
    elevation: 8,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
      side: BorderSide(
        color: isError ? Palette.toastErrorLine : Palette.toastLine,
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 20, 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          Icon(
            isError ? Icons.error_rounded : Icons.check_circle_rounded,
            size: 22,
            color: Colors.white,
          ),
          Flexible(
            child: Text(
              message,
              style: textStyle(15, weight: 700, color: Colors.white),
            ),
          ),
        ],
      ),
    ),
  );
}
