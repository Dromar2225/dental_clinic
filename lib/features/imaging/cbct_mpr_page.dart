import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:dental_clinic/theme/clinic_ui.dart';
import 'package:uuid/uuid.dart';

import 'dicom_series.dart';

/// Orthogonal views of an aligned DICOM stack. Coordinates are voxel indices.
class CbctMprPage extends StatefulWidget {
  const CbctMprPage({
    required this.paths,
    required this.geometry,
    this.onOriginal,
    this.seriesCount = 1,
    this.seriesIndex = 0,
    this.onSeriesChanged,
    super.key,
  });
  final List<String> paths;
  final DicomVolumeGeometry geometry;
  final VoidCallback? onOriginal;
  final int seriesCount, seriesIndex;
  final ValueChanged<int>? onSeriesChanged;
  @override
  State<CbctMprPage> createState() => _CbctMprPageState();
}

class _CbctMprPageState extends State<CbctMprPage> {
  static const _channel = MethodChannel('ed_dicom_viewer');
  static const _names = ['محوري', 'إكليلي', 'سهمي'];
  final _id = const Uuid().v4();
  final _images = <int, ui.Image>{};
  final _rendered = <int, String>{};
  final _shownIndices = <int, int>{};
  final _points = List.generate(3, (_) => <Offset>[]);
  final _zoom = List.generate(3, (_) => TransformationController());
  late int _x, _y, _z;
  int _plane = 0, _generation = 0;
  bool _ready = false, _rendering = false, _grid = true, _measure = false;
  String? _error;
  Timer? _progressTimer;
  Timer? _playback;
  bool _playing = false;
  int _completed = 0;
  bool _polling = false;
  double _center = 0, _window = 1, _defaultCenter = 0, _defaultWindow = 1;
  late final DicomVolumeGeometry g = _displayGeometry(widget.geometry);

  static DicomVolumeGeometry _displayGeometry(DicomVolumeGeometry source) {
    final scale = [
      1.0,
      512 / source.width,
      512 / source.height,
      math.sqrt(120000000 / (source.width * source.height * source.depth)),
    ].reduce(math.min);
    final w = math.max(2, (source.width * scale).floor());
    final h = math.max(2, (source.height * scale).floor());
    return DicomVolumeGeometry(
      w,
      h,
      source.depth,
      source.spacingX * (source.width - 1) / (w - 1),
      source.spacingY * (source.height - 1) / (h - 1),
      source.spacingZ,
    );
  }

  @override
  void initState() {
    super.initState();
    _x = g.width ~/ 2;
    _y = g.height ~/ 2;
    _z = g.depth ~/ 2;
    _prepare();
  }

  Future<void> _prepare() async {
    _progressTimer = Timer.periodic(const Duration(milliseconds: 700), (
      _,
    ) async {
      if (_polling || !mounted) return;
      _polling = true;
      try {
        final count = await _channel.invokeMethod<int>('volumeProgress', {
          'id': _id,
        });
        if (mounted && !_ready && count != null && count != _completed) {
          setState(() => _completed = count);
        }
      } catch (_) {
        // Progress is optional.
      } finally {
        _polling = false;
      }
    });
    try {
      final info = await _channel
          .invokeMapMethod<String, dynamic>('prepareVolume', {
            'id': _id,
            'paths': widget.paths,
            'width': widget.geometry.width,
            'height': widget.geometry.height,
            'outputWidth': g.width,
            'outputHeight': g.height,
          });
      if (!mounted) return;
      setState(() {
        _center = _defaultCenter = (info!['center'] as num).toDouble();
        _window = _defaultWindow = (info['window'] as num).toDouble();
        _ready = true;
      });
      _refresh();
    } catch (error) {
      final reason = error is PlatformException ? error.details : null;
      if (mounted)
        setState(
          () => _error = switch (reason) {
            'Insufficient storage' => 'مساحة الجهاز غير كافية لتجهيز المقاطع.',
            'Unsupported volume size' => 'حجم الدراسة يتجاوز الحد المدعوم.',
            'Inconsistent image dimensions' ||
            'Inconsistent photometric interpretation' ||
            'Unsupported pixel layout' =>
              'تنسيق مقاطع هذه الدراسة غير مدعوم في العرض المتعدد.',
            _ => 'تعذر تجهيز المقاطع المتعددة. يمكنك فتح عارض الشرائح العادي.',
          },
        );
    } finally {
      _progressTimer?.cancel();
    }
  }

  @override
  void dispose() {
    _progressTimer?.cancel();
    _playback?.cancel();
    _channel.invokeMethod<void>('closeVolume', {'id': _id}).catchError((_) {});
    for (final image in _images.values) {
      image.dispose();
    }
    for (final controller in _zoom) {
      controller.dispose();
    }
    super.dispose();
  }

  int _index(int p) => [_z, _y, _x][p];
  int _count(int p) => [g.depth, g.height, g.width][p];
  String _key(int p) => '${_index(p)}:$_center:$_window';
  List<int> get _visible => _grid ? [_plane, ..._others] : [_plane];
  List<int> get _others => [
    for (var p = 0; p < 3; p++)
      if (p != _plane) p,
  ];

  void _selectPlane(int p) {
    _stopPlayback();
    setState(() => _plane = p);
    _refresh();
  }

  void _stopPlayback() {
    _playback?.cancel();
    if (_playing && mounted) setState(() => _playing = false);
  }

  void _togglePlayback() {
    if (_playing) {
      _stopPlayback();
      return;
    }
    if (_index(_plane) == _count(_plane) - 1) _move(_plane, 0);
    setState(() => _playing = true);
    _playback = Timer.periodic(const Duration(milliseconds: 67), (_) {
      if (!mounted || _rendered[_plane] != _key(_plane)) return;
      if (_index(_plane) >= _count(_plane) - 1) {
        _stopPlayback();
        return;
      }
      _move(_plane, _index(_plane) + 1);
    });
  }

  Widget _localizer(int p) => Padding(
    padding: const EdgeInsets.all(3),
    child: Material(
      color: const Color(0xff202929),
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _selectPlane(p),
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: _images[p] == null
                    ? const CircularProgressIndicator(strokeWidth: 2)
                    : RawImage(image: _images[p], fit: BoxFit.contain),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                '${_names[p]} · ${(_shownIndices[p] ?? _index(p)) + 1}',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _workspace() => LayoutBuilder(
    builder: (context, size) {
      if (!_grid) return _pane(_plane);
      if (size.maxWidth > size.maxHeight * 1.15) {
        return Row(
          children: [
            SizedBox(
              width: math.min(190, size.maxWidth * .24),
              child: Column(
                children: [
                  for (final p in _others) Expanded(child: _localizer(p)),
                ],
              ),
            ),
            Expanded(child: _pane(_plane)),
          ],
        );
      }
      return Column(
        children: [
          SizedBox(
            height: math.min(150, size.maxHeight * .23),
            child: Row(
              children: [
                for (final p in _others) Expanded(child: _localizer(p)),
              ],
            ),
          ),
          Expanded(child: _pane(_plane)),
        ],
      );
    },
  );

  void _refresh() {
    _generation++;
    if (_ready && !_rendering) _render();
  }

  Future<void> _render() async {
    _rendering = true;
    try {
      while (mounted && _ready) {
        final generation = _generation;
        for (final p in _visible) {
          if (_rendered[p] == _key(p)) continue;
          final key = _key(p);
          final index = _index(p);
          try {
            final frame = await _channel
                .invokeMapMethod<String, dynamic>('renderVolume', {
                  'id': _id,
                  'plane': p,
                  'index': index,
                  'center': _center,
                  'window': _window,
                });
            final completer = Completer<ui.Image>();
            ui.decodeImageFromPixels(
              frame!['rgba'] as Uint8List,
              frame['width'] as int,
              frame['height'] as int,
              ui.PixelFormat.rgba8888,
              completer.complete,
            );
            final image = await completer.future;
            if (!mounted) {
              image.dispose();
              break;
            }
            final old = _images[p];
            setState(() {
              _images[p] = image;
              _rendered[p] = key;
              _shownIndices[p] = index;
              _error = null;
            });
            old?.dispose();
          } catch (_) {
            if (mounted && generation == _generation) {
              setState(
                () => _error = 'تعذر عرض المقطع. ارجع إلى عارض الشرائح.',
              );
            }
            break;
          }
        }
        if (generation == _generation) break;
      }
    } finally {
      _rendering = false;
    }
  }

  void _move(int p, int value) {
    final v = value.clamp(0, _count(p) - 1);
    setState(() {
      if (v != _index(p)) {
        for (final points in _points) {
          points.clear();
        }
      }
      if (p == 0) _z = v;
      if (p == 1) _y = v;
      if (p == 2) _x = v;
    });
    _refresh();
  }

  Offset _cross(int p) => p == 0
      ? Offset(_x / (g.width - 1), _y / (g.height - 1))
      : p == 1
      ? Offset(_x / (g.width - 1), 1 - _z / (g.depth - 1))
      : Offset(_y / (g.height - 1), 1 - _z / (g.depth - 1));

  void _tap(int p, Offset point) {
    if (_rendered[p] != _key(p)) return;
    final q = Offset(point.dx.clamp(0.0, 1.0), point.dy.clamp(0.0, 1.0));
    setState(() {
      if (!_measure) {
        for (final points in _points) {
          points.clear();
        }
      }
      if (_measure) {
        if (_points[p].length == 2) _points[p].clear();
        _points[p].add(q);
      } else if (p == 0) {
        _x = (q.dx * (g.width - 1)).round();
        _y = (q.dy * (g.height - 1)).round();
      } else {
        _z = ((1 - q.dy) * (g.depth - 1)).round();
        if (p == 1) {
          _x = (q.dx * (g.width - 1)).round();
        } else {
          _y = (q.dx * (g.height - 1)).round();
        }
      }
    });
    if (!_measure) _refresh();
  }

  double? _distance(int p) {
    if (_points[p].length != 2) return null;
    final d = _points[p][1] - _points[p][0];
    final sx = p == 2
        ? (g.height - 1) * g.spacingY
        : (g.width - 1) * g.spacingX;
    final sy = p == 0
        ? (g.height - 1) * g.spacingY
        : (g.depth - 1) * g.spacingZ;
    return Offset(d.dx * sx, d.dy * sy).distance;
  }

  Widget _pane(int p) {
    final aspect = p == 0
        ? g.width * g.spacingX / (g.height * g.spacingY)
        : p == 1
        ? g.width * g.spacingX / (g.depth * g.spacingZ)
        : g.height * g.spacingY / (g.depth * g.spacingZ);
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${_names[p]} · ${_index(p) + 1}/${_count(p)}',
                style: const TextStyle(color: Colors.white),
              ),
            ),
            IconButton(
              tooltip: 'إعادة التكبير',
              onPressed: () => _zoom[p].value = Matrix4.identity(),
              icon: const Icon(
                Icons.center_focus_strong,
                color: Colors.white70,
              ),
            ),
          ],
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = applyBoxFit(
                BoxFit.contain,
                Size(aspect, 1),
                constraints.biggest,
              ).destination;
              return InteractiveViewer(
                transformationController: _zoom[p],
                minScale: 1,
                maxScale: 8,
                panEnabled: !_measure,
                scaleEnabled: !_measure,
                child: Center(
                  child: SizedBox(
                    width: size.width,
                    height: size.height,
                    child: GestureDetector(
                      onTapUp: (e) => _tap(
                        p,
                        Offset(
                          e.localPosition.dx / size.width,
                          e.localPosition.dy / size.height,
                        ),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (_images[p] != null)
                            Opacity(
                              opacity: 1,
                              child: RawImage(
                                image: _images[p],
                                fit: BoxFit.fill,
                              ),
                            )
                          else
                            const Center(
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          CustomPaint(
                            painter: _Marks(
                              _measure || _rendered[p] != _key(p)
                                  ? null
                                  : _cross(p),
                              _rendered[p] == _key(p) ? _points[p] : const [],
                            ),
                          ),
                          if (_images[p] != null && _rendered[p] != _key(p))
                            Positioned(
                              top: 4,
                              left: 4,
                              child: Text(
                                'المعروض ${(_shownIndices[p] ?? 0) + 1}',
                                style: const TextStyle(
                                  color: Colors.amber,
                                  backgroundColor: Colors.black87,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (_distance(p) case final d?)
          Text(
            '${d.toStringAsFixed(1)} مم · تقديري',
            style: const TextStyle(color: Colors.amber),
          ),
        Row(
          children: [
            IconButton(
              tooltip: _playing ? 'إيقاف التشغيل' : 'تشغيل المقاطع',
              onPressed: _togglePlayback,
              color: Colors.tealAccent,
              icon: Icon(_playing ? Icons.pause_circle : Icons.play_circle),
            ),
            Expanded(
              child: Slider(
                value: _index(p).toDouble(),
                max: (_count(p) - 1).toDouble(),
                onChangeStart: (_) => _stopPlayback(),
                onChanged: (v) => _move(p, v.round()),
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: ClinicPreferences.direction,
    child: Scaffold(
      backgroundColor: const Color(0xff101414),
      appBar: AppBar(
        backgroundColor: const Color(0xff101414),
        foregroundColor: Colors.white,
        title: const Text('عارض CBCT', overflow: TextOverflow.ellipsis),
        actions: [
          if (widget.seriesCount > 1 && widget.onSeriesChanged != null)
            PopupMenuButton<int>(
              tooltip: 'السلاسل الأخرى في الدراسة',
              initialValue: widget.seriesIndex,
              onSelected: widget.onSeriesChanged,
              itemBuilder: (_) => [
                for (var i = 0; i < widget.seriesCount; i++)
                  PopupMenuItem(value: i, child: Text('السلسلة ${i + 1}')),
              ],
            ),
          if (widget.onOriginal != null)
            IconButton(
              tooltip: 'الشرائح الأصلية',
              onPressed: () {
                _stopPlayback();
                widget.onOriginal?.call();
              },
              icon: const Icon(Icons.layers_outlined),
            ),
          IconButton(
            tooltip: 'قياس المسافة',
            onPressed: !_ready
                ? null
                : () => setState(() {
                    _measure = !_measure;
                    for (final p in _points) {
                      p.clear();
                    }
                  }),
            icon: Icon(Icons.straighten, color: _measure ? Colors.amber : null),
          ),
          IconButton(
            tooltip: 'عرض المستويات معاً',
            onPressed: !_ready
                ? null
                : () => setState(() {
                    _grid = !_grid;
                    _refresh();
                  }),
            icon: Icon(_grid ? Icons.crop_square : Icons.dashboard_outlined),
          ),
          IconButton(
            tooltip: 'السطوع والتباين',
            onPressed: !_ready ? null : _windowControls,
            icon: const Icon(Icons.brightness_6_outlined),
          ),
        ],
      ),
      body: _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() => _error = null);
                      if (_ready) {
                        _refresh();
                      } else {
                        _prepare();
                      }
                    },
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            )
          : !_ready
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 240,
                    child: LinearProgressIndicator(
                      value: _completed == 0
                          ? null
                          : (_completed / g.depth).clamp(0.0, 1.0),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'جارٍ تجهيز المقاطع · $_completed / ${g.depth}',
                    style: const TextStyle(color: Colors.white),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                if (!_grid)
                  SegmentedButton<int>(
                    style: ButtonStyle(
                      foregroundColor: WidgetStateProperty.resolveWith(
                        (states) => states.contains(WidgetState.selected)
                            ? Colors.black87
                            : Colors.white70,
                      ),
                    ),
                    segments: [
                      for (var p = 0; p < 3; p++)
                        ButtonSegment(value: p, label: Text(_names[p])),
                    ],
                    selected: {_plane},
                    onSelectionChanged: (v) {
                      setState(() => _plane = v.first);
                      _refresh();
                    },
                  ),
                Expanded(child: _workspace()),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text(
                      _measure
                          ? 'اضغط نقطتين في المقطع لقياس المسافة التقديرية'
                          : 'المس المقطع لتحريك المؤشر المشترك، واستخدم إصبعين للتكبير',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
    ),
  );

  void _windowControls() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('السطوع والتباين'),
                Text('مركز النافذة ${_center.toStringAsFixed(0)}'),
                Slider(
                  value: ((_center - _defaultCenter) / _defaultWindow).clamp(
                    -1.0,
                    1.0,
                  ),
                  min: -1,
                  max: 1,
                  onChanged: (v) {
                    setState(
                      () => _center = _defaultCenter + v * _defaultWindow,
                    );
                    refresh(() {});
                    _refresh();
                  },
                ),
                Text('عرض النافذة ${_window.toStringAsFixed(0)}'),
                Slider(
                  value: (_window / _defaultWindow).clamp(.1, 2.0),
                  min: .1,
                  max: 2,
                  onChanged: (v) {
                    setState(() => _window = v * _defaultWindow);
                    refresh(() {});
                    _refresh();
                  },
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _center = _defaultCenter;
                      _window = _defaultWindow;
                    });
                    refresh(() {});
                    _refresh();
                  },
                  child: const Text('استعادة الإعدادات'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Marks extends CustomPainter {
  const _Marks(this.cross, this.points);
  final Offset? cross;
  final List<Offset> points;
  @override
  void paint(Canvas canvas, Size size) {
    Offset at(Offset p) => Offset(p.dx * size.width, p.dy * size.height);
    final paint = Paint()
      ..color = Colors.cyanAccent.withValues(alpha: .8)
      ..strokeWidth = 1;
    if (cross != null) {
      final c = at(cross!);
      canvas.drawLine(Offset(0, c.dy), Offset(size.width, c.dy), paint);
      canvas.drawLine(Offset(c.dx, 0), Offset(c.dx, size.height), paint);
    }
    paint.color = Colors.amber;
    for (final p in points) {
      canvas.drawCircle(at(p), 3, paint);
    }
    if (points.length == 2)
      canvas.drawLine(at(points[0]), at(points[1]), paint);
  }

  @override
  bool shouldRepaint(covariant _Marks oldDelegate) => true;
}
