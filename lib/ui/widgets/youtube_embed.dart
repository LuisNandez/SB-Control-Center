import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

import 'app_title_bar.dart' show WindowChrome;
import 'package:webview_flutter_windows/webview_flutter_windows.dart';

/// Extrae el ID de vídeo de lo que haya dentro de [youtube]...[/youtube]:
/// puede ser el ID suelto o una URL (watch?v=, youtu.be/, embed/, shorts/).
String? parseYoutubeId(String raw) {
  final text = raw.trim();
  if (RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(text)) return text;
  final m = RegExp(
    r'(?:youtube(?:-nocookie)?\.com/(?:watch\?(?:.*&)?v=|embed/|shorts/|v/)|youtu\.be/)([A-Za-z0-9_-]{11})',
    caseSensitive: false,
  ).firstMatch(text);
  return m?.group(1);
}

/// Vídeo de YouTube para las descripciones. Al principio es solo la miniatura
/// con un botón de play (barato, no crea ningún WebView mientras la descripción
/// se monta por tandas). Al pulsar:
///  - Windows: se reproduce dentro de la propia descripción (WebView2).
///  - Linux / macOS: se abre en el navegador.
class YoutubeEmbed extends StatefulWidget {
  const YoutubeEmbed({super.key, required this.videoId});
  final String videoId;

  @override
  State<YoutubeEmbed> createState() => _YoutubeEmbedState();
}

class _YoutubeEmbedState extends State<YoutubeEmbed> {
  bool _playing = false;

  Uri get _watchUrl =>
      Uri.parse('https://www.youtube.com/watch?v=${widget.videoId}');

  void _onTap() {
    if (Platform.isWindows) {
      setState(() => _playing = true);
    } else {
      launchUrl(_watchUrl, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: _playing
                ? _InlineYoutubePlayer(
                    videoId: widget.videoId,
                    onFallback: () {
                      launchUrl(_watchUrl, mode: LaunchMode.externalApplication);
                      if (mounted) setState(() => _playing = false);
                    },
                  )
                : _Thumbnail(videoId: widget.videoId, onTap: _onTap),
          ),
        ),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.videoId, required this.onTap});
  final String videoId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Colors.black),
            Image.network(
              'https://img.youtube.com/vi/$videoId/hqdefault.jpg',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
            Center(
              child: Container(
                width: 64,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xE6FF0000),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 36,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineYoutubePlayer extends StatefulWidget {
  const _InlineYoutubePlayer({required this.videoId, required this.onFallback});
  final String videoId;
  final VoidCallback onFallback;

  @override
  State<_InlineYoutubePlayer> createState() => _InlineYoutubePlayerState();
}

class _InlineYoutubePlayerState extends State<_InlineYoutubePlayer> {
  final WebviewController _controller = WebviewController();
  bool _ready = false;
  bool _failed = false;
  bool _fullscreen = false;
  Directory? _tmpDir;
  StreamSubscription<bool>? _fsSub;
  OverlayEntry? _fsEntry;
  OverlayState? _rootOverlay;
  bool _chromeWasFullScreen = false;
  Future<void> _osFsChain = Future.value();

  /// false (por defecto): la pantalla completa llena la ventana de la app al
  /// instante y oculta la barra de título. true: además pone la ventana en
  /// pantalla completa del sistema (más lento y con parpadeo en Windows).
  static const bool _osFullscreen = false;

  // Host virtual: da al reproductor un origen https "real" (y por tanto un
  // Referer), que es lo que exige YouTube para evitar el error 153.
  static const _host = 'appassets.example';

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      // Permite el autoplay sin un segundo clic dentro del reproductor. Solo
      // se aplica si aún no hay otro WebView vivo en la app (el entorno de
      // WebView2 se comparte); si lo hay, lanza una excepción y se ignora.
      try {
        await WebviewController.initializeEnvironment(
          additionalArguments: '--autoplay-policy=no-user-gesture-required',
        );
      } catch (_) {}

      await _controller.initialize();
      await _controller.setBackgroundColor(Colors.black);
      await _controller.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);

      // Pantalla completa: cuando la página pide fullscreen (botón del
      // reproductor), el WebView pasa a ocupar toda la ventana.
      _fsSub = _controller.containsFullScreenElementChanged.listen(
        _onFullscreenChanged,
      );

      final id = widget.videoId;
      final origin = Uri.encodeComponent('https://$_host');
      final html = '''<!doctype html>
<html><head><meta charset="utf-8">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>html,body{margin:0;height:100%;background:#000;overflow:hidden}
iframe{border:0;width:100%;height:100%}</style></head>
<body><iframe
  src="https://www.youtube.com/embed/$id?autoplay=1&rel=0&playsinline=1&origin=$origin"
  allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
  referrerpolicy="strict-origin-when-cross-origin"
  allowfullscreen></iframe></body></html>''';

      _tmpDir = await Directory.systemTemp.createTemp('sbcc_yt_');
      await File('${_tmpDir!.path}${Platform.pathSeparator}player.html')
          .writeAsString(html);

      await _controller.addVirtualHostNameMapping(
        _host,
        _tmpDir!.path,
        WebviewHostResourceAccessKind.allow,
      );
      await _controller.loadUrl('https://$_host/player.html');
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      // Normalmente: falta el runtime de WebView2.
      if (mounted) {
        setState(() => _failed = true);
        widget.onFallback();
      }
    }
  }

  void _onFullscreenChanged(bool enter) {
    if (!mounted || enter == _fullscreen) return;
    if (enter) {
      _chromeWasFullScreen = WindowChrome.fullScreen.value;
      _rootOverlay = Overlay.of(context, rootOverlay: true);
      _fsEntry = OverlayEntry(
        builder: (_) => Positioned.fill(
          child: ColoredBox(color: Colors.black, child: Webview(_controller)),
        ),
      );
      _rootOverlay!.insert(_fsEntry!);
      setState(() => _fullscreen = true);
      // Oculta la barra de título / botones de ventana de la app.
      WindowChrome.fullScreen.value = true;
    } else {
      _closeOverlay();
      setState(() => _fullscreen = false);
      WindowChrome.fullScreen.value = _chromeWasFullScreen;
    }
    if (_osFullscreen) {
      // Encadenado para que entrar y salir nunca se solapen.
      _osFsChain = _osFsChain.then((_) async {
        try {
          await windowManager.setFullScreen(enter);
        } catch (_) {}
      });
    }
  }

  void _closeOverlay() {
    _fsEntry?.remove();
    _fsEntry?.dispose();
    _fsEntry = null;
  }

  @override
  void dispose() {
    _fsSub?.cancel();
    if (_fullscreen) {
      _closeOverlay();
      WindowChrome.fullScreen.value = _chromeWasFullScreen;
      if (_osFullscreen) {
        _osFsChain = _osFsChain.then((_) async {
          try {
            await windowManager.setFullScreen(false);
          } catch (_) {}
        });
      }
    }
    try {
      _controller.dispose();
    } catch (_) {}
    try {
      _tmpDir?.delete(recursive: true);
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Mientras está en pantalla completa, el WebView se pinta en el overlay;
    // aquí solo se deja el hueco negro (un mismo WebView no puede tener dos
    // tamaños a la vez).
    if (_failed || !_ready || _fullscreen) {
      return ColoredBox(
        color: Colors.black,
        child: Center(
          child: _fullscreen
              ? const SizedBox.shrink()
              : const CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    return _ScrollShield(child: Webview(_controller));
  }
}

/// Evita que arrastrar o usar la rueda sobre el vídeo (barra de volumen,
/// de progreso, mover el ratón con clic pulsado...) haga scroll del panel que
/// contiene la descripción. El WebView sigue recibiendo todos los eventos
/// porque estos se le reenvían por separado, sin pasar por la arena de gestos.
class _ScrollShield extends StatelessWidget {
  const _ScrollShield({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Listener(
      // Rueda del ratón: se registra antes que el Scrollable ancestro, así
      // que es quien se queda con el evento y el panel no se mueve.
      onPointerSignal: (event) {
        GestureBinding.instance.pointerSignalResolver.register(event, (_) {});
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // Arrastres: compiten en la arena con el scroll del panel y ganan
        // por estar más cerca del vídeo.
        onVerticalDragUpdate: (_) {},
        onHorizontalDragUpdate: (_) {},
        child: child,
      ),
    );
  }
}
