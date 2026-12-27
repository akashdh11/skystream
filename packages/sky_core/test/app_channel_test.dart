import 'package:sky_core/sky_core.dart';
import 'package:test/test.dart';

void main() {
  test(
    'SKYSTREAM_CHANNEL=preview is preview',
    () => expect(
      AppChannel.resolve(channelDefine: 'preview', flavorDefine: ''),
      AppChannel.preview,
    ),
  );
  test(
    'the flavor stands in when the define is absent',
    () => expect(
      AppChannel.resolve(channelDefine: '', flavorDefine: 'preview'),
      AppChannel.preview,
    ),
  );
  test(
    'nothing set is production',
    () => expect(
      AppChannel.resolve(channelDefine: '', flavorDefine: ''),
      AppChannel.production,
    ),
  );
  test(
    'the define wins over the flavor',
    () => expect(
      AppChannel.resolve(channelDefine: 'production', flavorDefine: 'preview'),
      AppChannel.production,
    ),
  );
  test(
    'an unknown channel is an error, not a guess',
    () => expect(
      () => AppChannel.resolve(channelDefine: 'previw', flavorDefine: ''),
      throwsArgumentError,
    ),
  );
  test('each channel names its data folders', () {
    expect(
      AppChannel.preview.supportDirectoryName('windows'),
      'SkyStream Preview',
    );
    expect(
      AppChannel.preview.supportDirectoryName('linux'),
      'dev.akash.skystream.preview',
    );
    expect(AppChannel.production.supportDirectoryName('windows'), 'SkyStream');
    expect(AppChannel.production.applicationId, 'dev.akash.skystream');
  });
  test(
    'a system whose folder the channel does not name is an error, not a guess',
    () => expect(
      () => AppChannel.production.supportDirectoryName('android'),
      throwsArgumentError,
    ),
  );
}
