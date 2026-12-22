// Model photo from Firebase Storage. In the browser it is drawn as a plain
// <img> element, which needs no download permission (CORS) from the bucket;
// on the phone it is cached on the device.
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

class NetPhoto extends StatelessWidget {
  final String imageUrl;
  final BoxFit? fit;
  final double? width, height;
  final Widget Function(BuildContext, String)? placeholder;
  final Widget Function(BuildContext, String, Object)? errorWidget;
  const NetPhoto({
    super.key,
    required this.imageUrl,
    this.fit,
    this.width,
    this.height,
    this.placeholder,
    this.errorWidget,
  });

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) {
      return CachedNetworkImage(
        imageUrl: imageUrl,
        fit: fit,
        width: width,
        height: height,
        placeholder: placeholder,
        errorWidget: errorWidget,
      );
    }
    // Flutter sets the address of the browser's <img> only when creating it.
    // If a reused list row gets a photo that is already loaded, the old <img>
    // stays and shows the previous model's picture. The key forces a new one.
    return Image.network(
      imageUrl,
      key: ValueKey(imageUrl),
      fit: fit,
      width: width,
      height: height,
      webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
      loadingBuilder: placeholder == null
          ? null
          : (c, child, p) => p == null ? child : placeholder!(c, imageUrl),
      errorBuilder: errorWidget == null
          ? null
          : (c, e, _) => errorWidget!(c, imageUrl, e),
    );
  }
}
