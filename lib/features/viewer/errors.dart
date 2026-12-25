import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:sheetviewer_core/sheetviewer_core.dart';

import '../../core/tr.dart';

/// Explains why a file could not be opened.
String errorText(BuildContext context, Object error) {
  String t(String en, String ko) => tr(context, en, ko);
  final tooLarge = t(
    'This file is too large to open on this device.',
    '파일이 너무 커서 이 기기에서 열 수 없습니다.',
  );
  return switch (error) {
    SheetException(kind: final kind) => switch (kind) {
      SheetError.encrypted => t(
        'This file is password protected. Password protected files are not '
            'supported.',
        '암호가 걸린 파일입니다. 암호 파일은 지원하지 않습니다.',
      ),
      SheetError.legacyXls => t(
        'This is an old .xls file, which is not supported yet. Save it as '
            '.xlsx or .csv and open it again.',
        '예전 .xls 형식은 아직 지원하지 않습니다. .xlsx나 .csv로 저장한 뒤 열어 주세요.',
      ),
      SheetError.corrupt => t(
        'The file is damaged or incomplete.',
        '파일이 손상되었거나 일부가 없습니다.',
      ),
      SheetError.unsupported => t(
        'This file format is not supported. You can open .xlsx, .xlsm, .csv '
            'and .tsv files.',
        '지원하지 않는 형식입니다. .xlsx, .xlsm, .csv, .tsv 파일을 열 수 있습니다.',
      ),
      SheetError.tooLarge => tooLarge,
      SheetError.unsupportedEncoding => t(
        'The text encoding of this file is not supported. Save it as UTF-8.',
        '지원하지 않는 문자 인코딩입니다. UTF-8로 저장해 주세요.',
      ),
    },
    PlatformException(code: 'tooLarge') || OutOfMemoryError() => tooLarge,
    PlatformException(code: 'gone') => t(
      'The file cannot be read anymore. It may have been moved or deleted. '
          'Open it again from where it is.',
      '파일을 더 읽을 수 없습니다. 옮겼거나 지웠을 수 있습니다. 파일이 있는 곳에서 다시 열어 주세요.',
    ),
    _ => t(
      'Could not open this file. It may be damaged.',
      '파일을 열지 못했습니다. 손상된 파일일 수 있습니다.',
    ),
  };
}
