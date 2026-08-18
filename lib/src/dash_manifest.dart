import 'dart:convert';

import 'models.dart';

String _xml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

String _baseUrls(List<String> urls, String kind) => [
  for (var index = 0; index < urls.length; index++)
    '        <BaseURL serviceLocation="$kind-$index">${_xml(urls[index])}</BaseURL>',
].join('\n');

String buildDashManifest(PlaySource source) {
  if (!source.isDash) {
    throw ArgumentError.value(source, 'source', 'DASH metadata is incomplete');
  }
  final duration = source.durationSeconds > 0 ? source.durationSeconds : 86400;
  final minBuffer = source.minBufferTime.clamp(0.5, 10).toString();
  return '''<?xml version="1.0" encoding="UTF-8"?>
<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" type="static" profiles="urn:mpeg:dash:profile:isoff-on-demand:2011" mediaPresentationDuration="PT${duration}S" minBufferTime="PT${minBuffer}S">
  <Period start="PT0S">
    <AdaptationSet id="1" contentType="video" mimeType="${_xml(source.videoMimeType)}" segmentAlignment="true" startWithSAP="1">
      <Representation id="video" bandwidth="${source.size}" codecs="${_xml(source.videoCodecs)}" width="${source.width}" height="${source.height}">
${_baseUrls(source.videoUrls, 'video')}
        <SegmentBase indexRange="${_xml(source.videoIndexRange)}">
          <Initialization range="${_xml(source.videoInitialization)}" />
        </SegmentBase>
      </Representation>
    </AdaptationSet>
    <AdaptationSet id="2" contentType="audio" mimeType="${_xml(source.audioMimeType)}" segmentAlignment="true" startWithSAP="1">
      <Representation id="audio" bandwidth="${source.audioBandwidth}" codecs="${_xml(source.audioCodecs)}">
${_baseUrls(source.audioUrls, 'audio')}
        <SegmentBase indexRange="${_xml(source.audioIndexRange)}">
          <Initialization range="${_xml(source.audioInitialization)}" />
        </SegmentBase>
      </Representation>
    </AdaptationSet>
  </Period>
</MPD>''';
}

Uri dashManifestDataUri(PlaySource source) => Uri.dataFromBytes(
  utf8.encode(buildDashManifest(source)),
  mimeType: 'application/dash+xml',
);
