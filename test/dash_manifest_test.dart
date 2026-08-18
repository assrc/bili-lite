import 'package:bili_lite/src/dash_manifest.dart';
import 'package:bili_lite/src/models.dart';
import 'package:test/test.dart';
import 'package:xml/xml.dart';

void main() {
  test('builds a valid on-demand DASH manifest for separate tracks', () {
    const source = PlaySource(
      url: 'https://video.example.test/v.m4s?a=1&b=2',
      backupUrls: ['https://backup.example.test/v.m4s?a=1&b=2'],
      audioUrl: 'https://audio.example.test/a.m4s?a=1&b=2',
      quality: 80,
      size: 2500000,
      width: 1920,
      height: 1080,
      durationSeconds: 49,
      videoCodecs: 'avc1.640028',
      videoInitialization: '0-999',
      videoIndexRange: '1000-1199',
      audioCodecs: 'mp4a.40.2',
      audioBandwidth: 128000,
      audioInitialization: '0-799',
      audioIndexRange: '800-999',
    );

    final manifest = buildDashManifest(source);
    final document = XmlDocument.parse(manifest);

    expect(source.isDash, isTrue);
    expect(document.rootElement.name.local, 'MPD');
    expect(document.findAllElements('AdaptationSet'), hasLength(2));
    expect(document.findAllElements('Representation'), hasLength(2));
    expect(document.findAllElements('BaseURL'), hasLength(3));
    expect(manifest, contains('a=1&amp;b=2'));
    expect(manifest, contains('mediaPresentationDuration="PT49S"'));
  });

  test('rejects incomplete DASH metadata', () {
    const source = PlaySource(
      url: 'https://example.test/video.mp4',
      quality: 64,
      size: 1,
    );

    expect(source.isDash, isFalse);
    expect(() => buildDashManifest(source), throwsArgumentError);
  });
}
