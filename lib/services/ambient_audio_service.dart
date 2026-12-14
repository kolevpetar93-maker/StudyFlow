import 'package:audioplayers/audioplayers.dart';

enum AmbientSound { nature, rain, piano, lofi }

extension AmbientSoundLabel on AmbientSound {
  String get label => switch (this) {
    AmbientSound.nature => 'Narava',
    AmbientSound.rain => 'Dež',
    AmbientSound.piano => 'Klavir',
    AmbientSound.lofi => 'Lo-fi',
  };

  // Piano is OGG to allow replacing it with a public-domain Mozart OGG
  // recording without editing the Dart code.
  String get assetName => switch (this) {
    AmbientSound.nature => 'audio/nature.mp3',
    AmbientSound.rain => 'audio/rain.mp3',
    AmbientSound.piano => 'audio/piano.ogg',
    AmbientSound.lofi => 'audio/lofi.mp3',
  };
}

class AmbientAudioService {
  final AudioPlayer _player = AudioPlayer();
  AmbientSound selected = AmbientSound.rain;
  bool playing = false;
  static const double defaultVolume = 0.45;
  double _volume = defaultVolume;

  Future<void> toggle() async {
    if (playing) {
      await _player.stop();
      playing = false;
      return;
    }
    await _player.setReleaseMode(ReleaseMode.loop);
    await _player.setVolume(_volume);
    await _player.play(AssetSource(selected.assetName));
    playing = true;
  }

  Future<void> changeSound(AmbientSound newSound) async {
    selected = newSound;
    if (playing) {
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.setVolume(_volume);
      await _player.play(AssetSource(selected.assetName));
    }
  }

  Future<void> setVolume(double value) async {
    _volume = value.clamp(0, 1);
    await _player.setVolume(_volume);
  }

  Future<void> dispose() async {
    await _player.dispose();
  }
}
