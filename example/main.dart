import 'package:voicevox_service/voicevox_service.dart';

void main() {
  final serv = VoicevoxService();
  if (!serv.init()) {
    return;
  }
  const text = 'こんにちは、ずんだもんなのだ';
  serv
    ..outputByName(
      text,
      speakerName: 'ずんだもん',
      styleName: 'ノーマル',
      outFile: 'output.wav',
    )
    ..destroy();
}
