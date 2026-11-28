import 'dart:convert';
import 'dart:typed_data';

/// 在线文本编辑器单次允许读取的最大字节数（1 MiB）。
const int maxEditableFileBytes = 1024 * 1024;

/// 文本文件探测结果。
///
/// - `text`：可编辑时是解码后的 UTF-8 文本，否则为 null；
/// - `isBinary`：含 NUL 或不是合法 UTF-8；
/// - `tooLarge`：超过 [maxEditableFileBytes]，不再尝试解码。
typedef TextFileProbe = ({String? text, bool isBinary, bool tooLarge});

/// 判断 [bytes] 能不能交给在线文本编辑器。
TextFileProbe probeTextFile(Uint8List bytes) {
  if (bytes.length > maxEditableFileBytes) {
    return (text: null, isBinary: false, tooLarge: true);
  }
  // NUL 是二进制文件最常见的特征，先粗筛再尝试 UTF-8 解码。
  if (bytes.contains(0)) {
    return (text: null, isBinary: true, tooLarge: false);
  }
  try {
    return (text: utf8.decode(bytes), isBinary: false, tooLarge: false);
  } on FormatException {
    return (text: null, isBinary: true, tooLarge: false);
  }
}
