/// روابط `baytna://` داخل التطبيق.
///
/// استخدمها سيرفرات البريد للتأكيد وإعادة تعيين كلمة السر، ويمكن استخدامها
/// لاحقًا لفتح إشعار معيّن داخل التطبيق (مثل `baytna://feed?entry=…`).
library;

import 'package:app_links/app_links.dart';

class DeepLinkService {
  DeepLinkService._();

  static final DeepLinkService instance = DeepLinkService._();

  final AppLinks _links = AppLinks();
  final StreamController<Uri> _controller = StreamController<Uri>.broadcast();
  bool _started = false;

  Stream<Uri> get stream => _controller.stream;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      final initial = await _links.getInitialLink();
      if (initial != null) _controller.add(initial);
      await _links.uriLinkStream.listen((uri) => _controller.add(uri));
    } on Object {
      // الروابط غيّرة؛ التطبيق يعمل تمامًا بدونها.
    }
  }

  void dispose() => _controller.close();
}
