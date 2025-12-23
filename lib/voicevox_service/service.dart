import 'dart:convert';
import 'dart:ffi';
import 'package:ffi/ffi.dart';
import 'package:voicevox_core/voicevox_core.dart';
import 'package:win32/win32.dart' as win32;
import 'style.dart';
import 'wav.dart';

String? _getCurrentDirectory() {
  const bufferLength = win32.MAX_PATH;
  final buffer = calloc<Uint16>(bufferLength);
  final ret = win32.GetCurrentDirectory(bufferLength, buffer.cast<Utf16>());
  String? result;
  if (ret > 0 && ret < bufferLength) {
    result = buffer.cast<Utf16>().toDartString();
  }
  calloc.free(buffer);
  return result;
}

bool _setCurrentDirectory(String path) {
  final pathPointer = path.toNativeUtf16();
  final result = win32.SetCurrentDirectory(pathPointer);
  win32.free(pathPointer);
  if (result == win32.FALSE) {
    return false;
  }
  return true;
}

class VoicevoxService {
  final engineDirPath = 'vv-engine';
  String get openJtalkDicPath =>
      '$engineDirPath/engine_internal/pyopenjtalk/open_jtalk_dic_utf_8-1.11';
  String get modelDirPath => '$engineDirPath/model';
  late List<String> vvmFileNames;
  late VoicevoxStyleManager styleManager;

  Pointer<Pointer<VoicevoxSynthesizer>> synthesizer = nullptr;

  ///
  /// Wavを作成する。
  ///
  /// @returns 生成されたWavインスタンス
  ///
  VoicevoxWav get createWav => VoicevoxWav(this);

  ///
  /// CoreおよびServiceの初期化を行う。
  ///
  /// @param [in] useEngineDll vv-engine内のdllを使用するかどうかのフラグ（初期値、true）
  ///
  /// @returns 可否フラグ
  ///
  bool init({bool useEngineDll = true}) {
    vvmFileNames = <String>[];
    styleManager = VoicevoxStyleManager()..initialize();
    if (useEngineDll) {
      VoicevoxCoreDynamicLibraryService().set(
        'core',
        '$engineDirPath/voicevox_core.dll',
      );
    }
    final initializeOptions = voicevoxMakeDefaultInitializeOptions();
    final onnxruntime = calloc<Pointer<VoicevoxOnnxruntime>>();
    final loadOnnxruntimeOptions = voicevoxMakeDefaultLoadOnnxruntimeOptions();
    final originCurrentDirectory = _getCurrentDirectory();
    if (useEngineDll) {
      _setCurrentDirectory(engineDirPath);
    }
    var result = voicevoxOnnxruntimeLoadOnce(
      loadOnnxruntimeOptions,
      onnxruntime,
    );
    if (useEngineDll) {
      _setCurrentDirectory(originCurrentDirectory!);
    }
    if (result != VOICEVOX_RESULT_OK) {
      print(voicevoxErrorResultToMessage(result));
      calloc.free(onnxruntime);
      return false;
    }
    final openJtalk = calloc<Pointer<OpenJtalkRc>>();
    voicevoxOpenJtalkRcNew(openJtalkDicPath, openJtalk);
    synthesizer = calloc<Pointer<VoicevoxSynthesizer>>();
    result = voicevoxSynthesizerNew(
      onnxruntime.value,
      openJtalk.value,
      initializeOptions,
      synthesizer,
    );
    voicevoxOpenJtalkRcDelete(openJtalk.value);
    calloc
      ..free(openJtalk)
      ..free(onnxruntime);
    if (result != VOICEVOX_RESULT_OK) {
      print(voicevoxErrorResultToMessage(result));
      calloc.free(synthesizer);
      return false;
    }
    return true;
  }

  ///
  /// Serviceの終了を行う。
  ///
  void destroy() {
    if (synthesizer != nullptr) {
      voicevoxSynthesizerDelete(synthesizer.value);
      calloc.free(synthesizer);
      synthesizer = nullptr;
    }
  }

  ///
  /// パスでモデルの読み込みを行う。
  ///
  /// @param [in] modelPath モデルのパス
  ///
  /// @returns 可否フラグ
  ///
  bool loadModel(String modelPath) {
    final model = calloc<Pointer<VoicevoxVoiceModelFile>>();
    var result = voicevoxVoiceModelFileOpen(modelPath, model);
    if (result != VOICEVOX_RESULT_OK) {
      print(voicevoxErrorResultToMessage(result));
      calloc.free(model);
      return false;
    }
    result = voicevoxSynthesizerLoadVoiceModel(synthesizer.value, model.value);
    if (result != VOICEVOX_RESULT_OK) {
      print(voicevoxErrorResultToMessage(result));
      voicevoxVoiceModelFileDelete(model.value);
      calloc.free(model);
      return false;
    }
    voicevoxVoiceModelFileDelete(model.value);
    calloc.free(model);
    return true;
  }

  ///
  /// スタイルIDでモデルの読み込みを行う。
  ///
  /// @param [in] styleId スタイルID
  ///
  /// @returns 可否フラグ
  ///
  bool loadById(int styleId) {
    final style = styleManager.getById(styleId);
    if (style == null) {
      return false;
    }
    if (vvmFileNames.contains(style.vvmFileName)) {
      return true;
    }
    final modelPath = '$modelDirPath/${style.vvmFileName}';
    if (!loadModel(modelPath)) {
      return false;
    }
    vvmFileNames.add(style.vvmFileName);
    return true;
  }

  String? _getJson(
    int mode,
    String text, {
    required int styleId,
    bool isKana = false,
  }) {
    if (!loadById(styleId)) {
      return null;
    }
    final outputJson = calloc<Pointer<Int8>>();
    late int result;
    switch (mode) {
      case 0:
        if (isKana) {
          result = voicevoxSynthesizerCreateAudioQueryFromKana(
            synthesizer.value,
            text,
            styleId,
            outputJson,
          );
        } else {
          result = voicevoxSynthesizerCreateAudioQuery(
            synthesizer.value,
            text,
            styleId,
            outputJson,
          );
        }
      case 1:
        if (isKana) {
          result = voicevoxSynthesizerCreateAccentPhrasesFromKana(
            synthesizer.value,
            text,
            styleId,
            outputJson,
          );
        } else {
          result = voicevoxSynthesizerCreateAccentPhrases(
            synthesizer.value,
            text,
            styleId,
            outputJson,
          );
        }
    }
    if (result != VOICEVOX_RESULT_OK) {
      print(voicevoxErrorResultToMessage(result));
      calloc.free(outputJson);
      return null;
    }
    final getJson = outputJson.value.cast<Utf8>().toDartString();
    voicevoxJsonFree(outputJson.value);
    calloc.free(outputJson);
    return getJson;
  }

  ///
  /// スタイル名でテキストからaquestalk記法の取得を行う。
  ///
  /// @param [in] text テキスト
  /// @param [in] speakerName　話者名
  /// @param [in] styleName スタイル名
  ///
  /// @returns aquestalk記法（失敗の場合はnull）
  ///
  String? getKanaByName(
    String text, {
    required String speakerName,
    required String styleName,
  }) {
    final style = styleManager.getByName(speakerName, styleName);
    if (style == null) {
      return null;
    }
    return getKana(text, styleId: style.styleId);
  }

  ///
  /// スタイルIDでテキストからaquestalk記法の取得を行う。
  ///
  /// @param [in] text テキスト
  /// @param [in] styleId スタイルID
  ///
  /// @returns aquestalk記法（失敗の場合はnull）
  ///
  String? getKana(String text, {required int styleId}) {
    final jsonSource = getAudioQuery(text, styleId: styleId);
    if (jsonSource != null) {
      final json = jsonDecode(jsonSource);
      // ignore: avoid_dynamic_calls
      return json['kana'] as String;
    }
    return null;
  }

  ///
  /// スタイル名でテキストからアクセント句のJSON形式文字列を取得する。
  ///
  /// @param [in] text テキスト
  /// @param [in] speakerName　話者名
  /// @param [in] styleName スタイル名
  /// @param [in] isKana aquestalk記法を使用するかどうかのフラグ（初期値、false）
  ///
  /// @returns アクセント句のJSON形式文字列（失敗の場合はnull）
  ///
  String? getAccentPhrasesByName(
    String text, {
    required String speakerName,
    required String styleName,
    bool isKana = false,
  }) {
    final style = styleManager.getByName(speakerName, styleName);
    if (style == null) {
      return null;
    }
    return getAccentPhrases(text, styleId: style.styleId, isKana: isKana);
  }

  ///
  /// スタイルIDでテキストからアクセント句のJSON形式文字列を取得する。
  ///
  /// @param [in] text テキスト
  /// @param [in] styleId スタイルID
  /// @param [in] isKana aquestalk記法を使用するかどうかのフラグ（初期値、false）
  ///
  /// @returns アクセント句のJSON形式文字列（失敗の場合はnull）
  ///
  String? getAccentPhrases(
    String text, {
    required int styleId,
    bool isKana = false,
  }) => _getJson(1, text, styleId: styleId, isKana: isKana);

  ///
  /// スタイル名でテキストからAudioQueryのJSON形式文字列を取得する。
  ///
  /// @param [in] text テキスト
  ///
  /// @param [in] speakerName　話者名
  /// @param [in] styleName スタイル名
  /// @param [in] isKana aquestalk記法を使用するかどうかのフラグ（初期値、false）
  ///
  /// @returns AudioQueryのJSON形式文字列（失敗の場合はnull）
  ///
  String? getAudioQueryByName(
    String text, {
    required String speakerName,
    required String styleName,
    bool isKana = false,
  }) {
    final style = styleManager.getByName(speakerName, styleName);
    if (style == null) {
      return null;
    }
    return getAudioQuery(text, styleId: style.styleId, isKana: isKana);
  }

  ///
  /// スタイルIDでテキストからAudioQueryのJSON形式文字列を取得する。
  ///
  /// @param [in] text テキスト
  /// @param [in] styleId スタイルID
  /// @param [in] isKana aquestalk記法を使用するかどうかのフラグ（初期値、false）
  ///
  /// @returns AudioQueryのJSON形式文字列（失敗の場合はnull）
  ///
  String? getAudioQuery(
    String text, {
    required int styleId,
    bool isKana = false,
  }) => _getJson(0, text, styleId: styleId, isKana: isKana);

  ///
  /// スタイル名でテキストからファイルに音声を出力する。
  ///
  /// @param [in] text テキスト
  /// @param [in] speakerName　話者名
  /// @param [in] styleName スタイル名
  /// @param [in] outFile 出力先
  /// @param [in] isKana aquestalk記法を使用するかどうかのフラグ（初期値、false）
  ///
  /// @returns 可否フラグ
  ///
  bool outputByName(
    String text, {
    required String speakerName,
    required String styleName,
    required String outFile,
    bool isKana = false,
  }) {
    final style = styleManager.getByName(speakerName, styleName);
    if (style == null) {
      return false;
    }
    return output(
      text,
      styleId: style.styleId,
      outFile: outFile,
      isKana: isKana,
    );
  }

  ///
  /// スタイルIDでテキストからファイルに音声を出力する。
  ///
  /// @param [in] text テキスト
  /// @param [in] styleId スタイルID
  /// @param [in] outFile 出力先
  /// @param [in] isKana aquestalk記法を使用するかどうかのフラグ（初期値、false）
  ///
  /// @returns 可否フラグ
  ///
  bool output(
    String text, {
    required int styleId,
    required String outFile,
    bool isKana = false,
  }) {
    final wav = createWav;
    var result = wav.synthesize(text, styleId: styleId, isKana: isKana);
    if (result) {
      result = wav.output(outFile);
      wav.destroy();
    }
    return result;
  }
}
