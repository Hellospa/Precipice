import 'package:share/share.dart';

/// 在线文本编辑器读取到的文件内容。
///
/// 二进制文件与超过服务端上限的文件只返回标志位，[content] 为空。
class FileContent {
  const FileContent({
    this.content = '',
    this.binary = false,
    this.tooLarge = false,
    this.size = 0,
  });

  /// UTF-8 文本；[binary] 或 [tooLarge] 时为空。
  final String content;

  /// 二进制文件，不能在线编辑。
  final bool binary;

  /// 超过服务端允许在线编辑的大小上限。
  final bool tooLarge;

  /// 原始字节数。
  final int size;

  bool get editable => !binary && !tooLarge;

  factory FileContent.fromJson(Map<String, dynamic> json) {
    return FileContent(
      content: json[WireKey.content] as String? ?? '',
      binary: json[WireKey.binary] as bool? ?? false,
      tooLarge: json[WireKey.tooLarge] as bool? ?? false,
      size: json[WireKey.size] as int? ?? 0,
    );
  }
}
