import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagescan/export/document_exporter.dart';
import 'package:pagescan/export/export_destinations.dart';
import 'package:pagescan/export/export_exception.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:share_plus/share_plus.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

class FakeSharePlatform extends SharePlatform with MockPlatformInterfaceMixin {
  FakeSharePlatform(this.result);

  final ShareResultStatus result;
  final shared = <ShareParams>[];

  @override
  Future<ShareResult> share(ShareParams params) async {
    shared.add(params);
    return ShareResult('', result);
  }
}

const pdf = (format: ExportFormat.pdf, paths: ['/x/Bills.pdf'], pageCount: 3);
const images = (
  format: ExportFormat.images,
  paths: ['/x/Bills-1.jpg', '/x/Bills-2.jpg'],
  pageCount: 2,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  group('share sheet', () {
    for (final (status, picked) in [
      (ShareResultStatus.success, true),
      (ShareResultStatus.unavailable, true),
      (ShareResultStatus.dismissed, false),
    ]) {
      test('$status means picked is $picked', () async {
        final sharer = SheetFileSharer(
          SharePlus.custom(FakeSharePlatform(status)),
        );

        expect(await sharer.share(pdf), picked);
      });
    }

    test('hands every image to the sheet at once, typed', () async {
      final platform = FakeSharePlatform(ShareResultStatus.success);

      await SheetFileSharer(SharePlus.custom(platform)).share(images);

      final files = platform.shared.single.files!;
      expect(files.map((f) => f.path), images.paths);
      expect(files.map((f) => f.mimeType), everyElement('image/jpeg'));
    });
  });

  group('save to Downloads', () {
    final calls = <MethodCall>[];
    setUp(calls.clear);
    tearDown(() => messenger.setMockMethodCallHandler(downloadsChannel, null));

    void answer(Object? Function(MethodCall call) handler) =>
        messenger.setMockMethodCallHandler(downloadsChannel, (call) async {
          calls.add(call);
          return handler(call);
        });

    test('saves each file under its own name and type', () async {
      answer((_) => null);

      await const MediaStoreDownloadsSaver().save(images);
      await const MediaStoreDownloadsSaver().save(pdf);

      Map<String, String> saved(String name, String mimeType) => {
        'path': '/x/$name',
        'name': name,
        'mimeType': mimeType,
      };
      expect(calls.map((c) => c.method), everyElement('save'));
      expect(calls.map((c) => c.arguments), [
        saved('Bills-1.jpg', 'image/jpeg'),
        saved('Bills-2.jpg', 'image/jpeg'),
        saved('Bills.pdf', 'application/pdf'),
      ]);
    });

    test('an Android older than 10 is explained in plain words', () async {
      answer((_) => throw PlatformException(code: 'unsupported'));

      await expectLater(
        const MediaStoreDownloadsSaver().save(pdf),
        throwsA(
          isA<SaveToDownloadsException>().having(
            (e) => e.message,
            'message',
            contains('Android 10'),
          ),
        ),
      );
    });

    test(
      'any other failure says the save failed and logs its code only',
      () async {
        final logged = <String?>[];
        final print = debugPrint;
        debugPrint = (message, {wrapWidth}) => logged.add(message);
        addTearDown(() => debugPrint = print);
        answer(
          (_) => throw PlatformException(
            code: 'io',
            message: '/data/cache/exports/Bills.pdf: open failed: ENOENT',
          ),
        );

        await expectLater(
          const MediaStoreDownloadsSaver().save(pdf),
          throwsA(isA<SaveToDownloadsException>()),
        );
        expect(logged, ['Save to Downloads failed (io)']);
      },
    );

    test('a partial save says how many pages are already there', () async {
      answer(
        (call) => (call.arguments as Map)['name'] == 'Bills-2.jpg'
            ? throw PlatformException(code: 'io', message: 'no space')
            : null,
      );

      await expectLater(
        const MediaStoreDownloadsSaver().save((
          format: ExportFormat.images,
          paths: ['/x/Bills-1.jpg', '/x/Bills-2.jpg', '/x/Bills-3.jpg'],
          pageCount: 3,
        )),
        throwsA(
          isA<SaveToDownloadsException>().having(
            (e) => e.message,
            'message',
            'Saved 1 of 3 pages to Downloads. Check there is free space and try again.',
          ),
        ),
      );
    });
  });
}
