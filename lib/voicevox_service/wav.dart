import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';
import 'package:voicevox_core/voicevox_core.dart';
import 'service.dart';

class VoicevoxWav {
  VoicevoxWav(this.service);

  VoicevoxService service;
  Pointer<Uint64> size = nullptr;
  Pointer<Pointer<Uint8>> memory = nullptr;
  var loaded = false;

  ///
  /// メモリの確保の確認を行う。
  ///
  /// @returns 可否フラグ
  ///
  bool isAllocated() => size != nullptr || memory != nullptr;

  ///
  /// メモリのロードの確認を行う。
  ///
  /// @returns 可否フラグ
  ///
  bool isLoaded() => loaded;

  ///
  /// メモリサイズの取得を行う。
  ///
  /// @returns メモリサイズ（失敗の場合はnull）
  ///
  int? getSize() => isLoaded() ? size.value : null;

  ///
  /// メモリの取得を行う。
  ///
  /// @returns メモリ（失敗の場合はnull）
  ///
  Pointer<Uint8>? getMemory() => isLoaded() ? memory.value : null;

  ///
  /// メモリの確保を行う。
  ///
  void allocate() {
    size = calloc<Uint64>();
    memory = calloc<Pointer<Uint8>>();
  }

  ///
  /// スタイル名でテキストから音声の作成を行う。
  ///
  /// @param [in] text テキスト
  /// @param [in] speakerName　話者名
  /// @param [in] styleName スタイル名
  /// @param [in] isKana aquestalk記法を使用するかどうかのフラグ（初期値、false）
  ///
  /// @returns 可否フラグ
  ///
  bool synthesizeByName(
    String text, {
    required String speakerName,
    required String styleName,
    bool isKana = false,
  }) {
    final style = service.styleManager.getByName(speakerName, styleName);
    if (style == null) {
      return false;
    }
    return synthesize(text, styleId: style.styleId, isKana: isKana);
  }

  ///
  /// スタイルIDでテキストから音声の作成を行う。
  ///
  /// @param [in] text テキスト
  /// @param [in] styleId スタイルID
  /// @param [in] isKana aquestalk記法を使用するかどうかのフラグ（初期値、false）
  ///
  /// @returns 可否フラグ
  ///
  bool synthesize(String text, {required int styleId, bool isKana = false}) {
    late int result;
    if (!service.loadById(styleId)) {
      return false;
    }
    if (isAllocated()) {
      destroy();
    }
    allocate();
    if (isKana) {
      result = voicevoxSynthesizerTtsFromKana(
        service.synthesizer.value,
        text,
        styleId,
        voicevoxMakeDefaultTtsOptions(),
        size,
        memory,
      );
    } else {
      result = voicevoxSynthesizerTts(
        service.synthesizer.value,
        text,
        styleId,
        voicevoxMakeDefaultTtsOptions(),
        size,
        memory,
      );
    }
    if (result != VOICEVOX_RESULT_OK) {
      print(voicevoxErrorResultToMessage(result));
      destroy();
      return false;
    }
    loaded = true;
    return true;
  }

  ///
  /// ファイルに音声を出力する。
  ///
  /// @param [in] outFile 出力先
  ///
  /// @returns 可否フラグ
  ///
  bool output(String outFile) {
    if (!isAllocated()) {
      return false;
    }
    final _ = File(outFile)
      ..writeAsBytesSync(memory.value.asTypedList(size.value));
    return true;
  }

  ///
  /// メモリの解放を行う。
  ///
  void destroy() {
    if (isAllocated()) {
      if (isLoaded()) {
        voicevoxWavFree(memory.value);
      }
      calloc
        ..free(size)
        ..free(memory);
      size = nullptr;
      memory = nullptr;
    }
    loaded = false;
  }
}
