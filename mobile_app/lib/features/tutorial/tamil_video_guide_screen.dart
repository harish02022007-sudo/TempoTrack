import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import '../../core/localization/app_strings.dart';
import '../../core/theme/app_theme.dart';

/// Offline bundled Tamil Video Guide player (accessible from More).
/// Plays assets/videos/tempotrack_tamil_guide.mp4 with Play/Pause, ±10s seek,
/// interactive scrubber, elapsed/total duration, and a clear Skip/Close button.
class TamilVideoGuideScreen extends StatefulWidget {
  const TamilVideoGuideScreen({super.key});

  @override
  State<TamilVideoGuideScreen> createState() => _TamilVideoGuideScreenState();
}

class _TamilVideoGuideScreenState extends State<TamilVideoGuideScreen> {
  late final VideoPlayerController _controller;
  bool _initialized = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.asset('assets/videos/tempotrack_tamil_guide.mp4')
      ..initialize().then((_) {
        if (!mounted) return;
        setState(() => _initialized = true);
        _controller.play();
      }).catchError((Object e) {
        if (!mounted) return;
        setState(() => _error = e.toString());
      });
    _controller.addListener(_onTick);
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onTick);
    _controller.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    final h = d.inHours;
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  void _seekBy(int seconds) {
    final target = _controller.value.position + Duration(seconds: seconds);
    final total = _controller.value.duration;
    if (target < Duration.zero) {
      _controller.seekTo(Duration.zero);
    } else if (target > total) {
      _controller.seekTo(total);
    } else {
      _controller.seekTo(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTamil = AppStringsScope.of(context).strings.isTamil;
    final val = _controller.value;

    return Scaffold(
      backgroundColor: const Color(0xFF070C16),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B1220),
        foregroundColor: Colors.white,
        title: Text(
          isTamil ? 'தமிழ் வீடியோ வழிகாட்டி' : 'Tamil Video Guide',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: AppColors.primaryBlue.withValues(alpha: 0.35),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
              icon: const Icon(Icons.skip_next_rounded, size: 18),
              label: Text(
                isTamil ? 'தவிர்' : 'Skip',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Video failed to load:\n$_error',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                ),
              )
            : !_initialized
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: AppColors.cyanAccent),
                        SizedBox(height: 12),
                        Text(
                          'Loading offline Tamil guide...',
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      const Spacer(),
                      GestureDetector(
                        onTap: () => val.isPlaying ? _controller.pause() : _controller.play(),
                        child: AspectRatio(
                          aspectRatio: val.aspectRatio == 0 ? 16 / 9 : val.aspectRatio,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              VideoPlayer(_controller),
                              if (!val.isPlaying)
                                Container(
                                  width: 64,
                                  height: 64,
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white54, width: 2),
                                  ),
                                  child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 42),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          children: [
                            VideoProgressIndicator(
                              _controller,
                              allowScrubbing: true,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              colors: const VideoProgressColors(
                                playedColor: AppColors.cyanAccent,
                                bufferedColor: Colors.white24,
                                backgroundColor: Colors.white12,
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(_fmt(val.position), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                Text(_fmt(val.duration), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                IconButton(
                                  onPressed: () => _seekBy(-10),
                                  icon: const Icon(Icons.replay_10_rounded, color: Colors.white, size: 32),
                                ),
                                const SizedBox(width: 18),
                                FloatingActionButton(
                                  backgroundColor: AppColors.primaryBlue,
                                  onPressed: () => val.isPlaying ? _controller.pause() : _controller.play(),
                                  child: Icon(
                                    val.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                    color: Colors.white,
                                    size: 32,
                                  ),
                                ),
                                const SizedBox(width: 18),
                                IconButton(
                                  onPressed: () => _seekBy(10),
                                  icon: const Icon(Icons.forward_10_rounded, color: Colors.white, size: 32),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () => Navigator.of(context).pop(),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Colors.white24),
                                  minimumSize: const Size.fromHeight(46),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                icon: const Icon(Icons.check_rounded),
                                label: Text(isTamil ? 'முடித்து திரும்பு' : 'Done & Return'),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}
