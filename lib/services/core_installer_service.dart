import 'dart:io';
import 'dart:convert';
import 'package:path/path.dart' as p;
import '../utils/version_utils.dart';
import 'file_manager_service.dart';

/// No existe el manifiesto de instalación. El texto visible se genera en la UI
/// con l10n.errorManifestNotFound.
class InstallManifestNotFoundException implements Exception {
  const InstallManifestNotFoundException();

  @override
  String toString() => 'Installation manifest not found. Cannot uninstall.';
}

/// "Recibo" de una instalación del núcleo (CNS): lo que la app VIO hacer al
/// instalar. El desinstalador se basa en esto y no en una lista fija, así que
/// sirve también para versiones futuras con otra estructura de archivos.
class InstallReceipt {
  InstallReceipt({
    this.component = 'cns',
    this.version,
    required this.owned,
    required this.createdDirs,
    required this.overwritten,
    required this.containers,
    this.fingerprint,
    this.adopted = false,
    String? installedAt,
  }) : installedAt = installedAt ?? DateTime.now().toIso8601String();

  final String component;
  final String? version;
  final String installedAt;

  /// Archivos que la instalación dejó (rutas relativas a SB, con '/').
  final Set<String> owned;

  /// Carpetas que NO existían antes y creó la instalación.
  final Set<String> createdDirs;

  /// Archivos que ya existían con otro contenido y se sobrescribieron: su
  /// original está guardado y se devuelve al desinstalar.
  final Set<String> overwritten;

  /// Contenedores de plugins aprendidos del paquete (p. ej. `DNA/Mods` con el
  /// plugin `DekCNS`): sirven para no llevarse el marco común si otros
  /// plugins lo usan.
  final List<Map<String, dynamic>> containers;

  /// Huella de la DLL principal del CNS que se instaló con este método
  /// (tamaño + hash). Si la DLL instalada cambia (otra versión, actualización
  /// manual…), este método ya no corresponde y no se usa para desinstalar.
  final String? fingerprint;

  /// true si el recibo se creó al "adoptar" una instalación hecha a mano.
  final bool adopted;

  Map<String, dynamic> toJson() => {
        'schema': 1,
        'component': component,
        'version': version,
        'installedAt': installedAt,
        'owned': owned.toList()..sort(),
        'createdDirs': createdDirs.toList()..sort(),
        'overwritten': overwritten.toList()..sort(),
        'containers': containers,
        'fingerprint': fingerprint,
        'adopted': adopted,
      };

  static InstallReceipt? fromJson(dynamic d) {
    if (d is! Map) return null;
    List<String> strs(dynamic v) =>
        v is List ? v.map((e) => e.toString()).toList() : <String>[];
    return InstallReceipt(
      component: (d['component'] ?? 'cns').toString(),
      version: d['version']?.toString(),
      installedAt: d['installedAt']?.toString(),
      owned: strs(d['owned']).toSet(),
      createdDirs: strs(d['createdDirs']).toSet(),
      overwritten: strs(d['overwritten']).toSet(),
      containers: d['containers'] is List
          ? (d['containers'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[],
      fingerprint: d['fingerprint']?.toString(),
      adopted: d['adopted'] == true,
    );
  }
}

/// Qué hizo una desinstalación (para contárselo al usuario).
class CoreUninstallReport {
  int removed = 0;
  int restored = 0;
  bool keptSharedFramework = false;
  bool userDataKept = false;
}

/// Resultado interno de apartar el CNS antiguo.
class _LegacyRetireReport {
  Map<String, dynamic>? oldNexusInfo;
  bool ue4ssRemoved = false;
  bool ue4ssKept = false;
  int looseDefaultsMoved = 0;
}

/// Resumen de una instalación del CNS nativo (para mostrarlo al usuario).
class CnsInstallReport {
  CnsInstallReport({this.version});

  final String? version;
  bool migratedFromLegacy = false;
  bool ue4ssRemoved = false;
  bool ue4ssKept = false;
  int looseDefaultsMoved = 0;

  /// Carpeta con lo que se apartó (null si no se apartó nada).
  String? backupPath;
}

/// El método de desinstalación guardado no corresponde al CNS instalado.
class CnsUninstallMethodMismatchException implements Exception {
  const CnsUninstallMethodMismatchException();

  @override
  String toString() =>
      'The installed CNS does not match any known uninstall method.';
}

class CoreInstallerService {
  static const String defaultUe4ssManifestContent = r'''
  ["dwmapi.dll","ue4ss","ue4ss/Default_UVTD_Configs","ue4ss/Default_UVTD_Configs/Config","ue4ss/Default_UVTD_Configs/Config/case_preserving_variants.json","ue4ss/Default_UVTD_Configs/Config/member_rename_map.json","ue4ss/Default_UVTD_Configs/Config/object_items.json","ue4ss/Default_UVTD_Configs/Config/pdbs_to_dump.json","ue4ss/Default_UVTD_Configs/Config/private_variables.json","ue4ss/Default_UVTD_Configs/Config/types_not_to_dump.json","ue4ss/Default_UVTD_Configs/Config/uprefix_to_fprefix.json","ue4ss/Default_UVTD_Configs/Config/valid_udt_names.json","ue4ss/Default_UVTD_Configs/Config/virtual_generator_includes.json","ue4ss/LICENSE","ue4ss/Mods","ue4ss/Mods/ActorDumperMod","ue4ss/Mods/ActorDumperMod/Scripts","ue4ss/Mods/ActorDumperMod/Scripts/main.lua","ue4ss/Mods/BPML_GenericFunctions","ue4ss/Mods/BPML_GenericFunctions/Scripts","ue4ss/Mods/BPML_GenericFunctions/Scripts/main.lua","ue4ss/Mods/BPModLoaderMod","ue4ss/Mods/BPModLoaderMod/load_order.txt","ue4ss/Mods/BPModLoaderMod/Scripts","ue4ss/Mods/BPModLoaderMod/Scripts/main.lua","ue4ss/Mods/CheatManagerEnablerMod","ue4ss/Mods/CheatManagerEnablerMod/Scripts","ue4ss/Mods/CheatManagerEnablerMod/Scripts/main.lua","ue4ss/Mods/ConsoleCommandsMod","ue4ss/Mods/ConsoleCommandsMod/Scripts","ue4ss/Mods/ConsoleCommandsMod/Scripts/dump_object.lua","ue4ss/Mods/ConsoleCommandsMod/Scripts/main.lua","ue4ss/Mods/ConsoleCommandsMod/Scripts/set.lua","ue4ss/Mods/ConsoleCommandsMod/Scripts/summon_unloaded_assets.lua","ue4ss/Mods/ConsoleEnablerMod","ue4ss/Mods/ConsoleEnablerMod/Scripts","ue4ss/Mods/ConsoleEnablerMod/Scripts/main.lua","ue4ss/Mods/jsbLuaProfilerMod","ue4ss/Mods/jsbLuaProfilerMod/Scripts","ue4ss/Mods/jsbLuaProfilerMod/Scripts/main.lua","ue4ss/Mods/Keybinds","ue4ss/Mods/Keybinds/Scripts","ue4ss/Mods/Keybinds/Scripts/main.lua","ue4ss/Mods/LineTraceMod","ue4ss/Mods/LineTraceMod/Scripts","ue4ss/Mods/LineTraceMod/Scripts/main.lua","ue4ss/Mods/mods.json","ue4ss/Mods/mods.txt","ue4ss/Mods/shared","ue4ss/Mods/shared/jsbProfiler","ue4ss/Mods/shared/jsbProfiler/jsbProfi.lua","ue4ss/Mods/shared/Types.lua","ue4ss/Mods/shared/UEHelpers","ue4ss/Mods/shared/UEHelpers/UEHelpers.lua","ue4ss/Mods/SplitScreenMod","ue4ss/Mods/SplitScreenMod/Scripts","ue4ss/Mods/SplitScreenMod/Scripts/main.lua","ue4ss/UE4SS-settings.ini","ue4ss/UE4SS.dll","ue4ss/UE4SS_Signatures","ue4ss/UE4SS_Signatures/FName_ToString.lua.example","ue4ss/UE4SS_Signatures/FText_Constructor.lua","ue4ss/UE4SS_Signatures/GNatives.lua","ue4ss/UE4SS_Signatures/GUObjectArray.lua","ue4ss/UE4SS_Signatures/GUObjectArray.lua.example","ue4ss/VTableLayout.ini"]
  ''';

  static const String defaultCnsManifestContent = r'''
  ["Binaries","Binaries/Win64","Binaries/Win64/ue4ss","Binaries/Win64/ue4ss/Mods","Binaries/Win64/ue4ss/Mods/DekCNS","Binaries/Win64/ue4ss/Mods/DekCNS/enabled.txt","Binaries/Win64/ue4ss/Mods/DekCNS/Scripts","Binaries/Win64/ue4ss/Mods/DekCNS/Scripts/config.lua","Binaries/Win64/ue4ss/Mods/DekCNS/Scripts/json.lua","Binaries/Win64/ue4ss/Mods/DekCNS/Scripts/main.lua","Binaries/Win64/ue4ss/nexus_info.json","Content","Content/Paks","Content/Paks/LogicMods","Content/Paks/LogicMods/DekCNS_P.pak","Content/Paks/LogicMods/DekCNS_P.ucas","Content/Paks/LogicMods/DekCNS_P.utoc","Content/Paks/~mods","Content/Paks/~mods/CustomNanosuitSystem","Content/Paks/~mods/CustomNanosuitSystem/DekCNS-DefaultAccessories.dekcns.json","Content/Paks/~mods/CustomNanosuitSystem/DekCNS-DefaultEarrings.dekcns.json","Content/Paks/~mods/CustomNanosuitSystem/DekCNS-DefaultFaces.dekcns.json","Content/Paks/~mods/CustomNanosuitSystem/DekCNS-DefaultHairs.dekcns.json","Content/Paks/~mods/CustomNanosuitSystem/DekCNS-DefaultOutfits.dekcns.json","Content/Paks/~mods/CustomNanosuitSystem/DekCNS-DefaultOutfitsAdam.dekcns.json","Content/Paks/~mods/CustomNanosuitSystem/DekCNS-DefaultOutfitsDrone.dekcns.json","Content/Paks/~mods/CustomNanosuitSystem/DekCNS-DefaultOutfitsLily.dekcns.json","Content/Paks/~mods/CustomNanosuitSystem/DekCNS-DefaultWeaponsTest.dekcns.json","Content/Paks/~mods/CustomNanosuitSystem/DekCNS-Defaults.dekcns.json"]
  ''';

  // ===========================================================================
  //  CNS NATIVO (3.x sobre DNA)  ·  sin UE4SS
  //
  //  Estructura del paquete (carpeta SB):
  //    SB/Binaries/Win64/version.dll        <- loader de DNA
  //    SB/DNA/DNA.dll, Core/, Profiles/     <- núcleo de DNA
  //    SB/DNA/Mods/DekCNS/DekCNS.dll (+ _P.pak/.utoc/.ucas)
  //    SB/Content/Paks/~mods/CustomNanosuitSystem/{Cosmetics,Animations}
  //  Datos del usuario (NO se tocan nunca): SB/DNA/Saved/**, DekCNS.sav.
  // ===========================================================================

  /// Lista de archivos del paquete nativo (relativa a la carpeta SB). Sirve para
  /// "adoptar" una instalación hecha a mano y generar su manifiesto.
  static const List<String> nativeCnsManifestPaths = [
    'Binaries',
    'Binaries/Win64',
    'Binaries/Win64/version.dll',
    'Content',
    'Content/Paks',
    'Content/Paks/~mods',
    'Content/Paks/~mods/CustomNanosuitSystem',
    'Content/Paks/~mods/CustomNanosuitSystem/Animations',
    'Content/Paks/~mods/CustomNanosuitSystem/Animations/DekCNS-AnimationsADAM.dekani.json',
    'Content/Paks/~mods/CustomNanosuitSystem/Animations/DekCNS-AnimationsEVE.dekani.json',
    'Content/Paks/~mods/CustomNanosuitSystem/Animations/DekCNS-AnimationsLILY.dekani.json',
    'Content/Paks/~mods/CustomNanosuitSystem/Cosmetics',
    'Content/Paks/~mods/CustomNanosuitSystem/Cosmetics/DekCNS-DefaultAccessories.dekcns.json',
    'Content/Paks/~mods/CustomNanosuitSystem/Cosmetics/DekCNS-DefaultEarrings.dekcns.json',
    'Content/Paks/~mods/CustomNanosuitSystem/Cosmetics/DekCNS-DefaultFaces.dekcns.json',
    'Content/Paks/~mods/CustomNanosuitSystem/Cosmetics/DekCNS-DefaultHairs.dekcns.json',
    'Content/Paks/~mods/CustomNanosuitSystem/Cosmetics/DekCNS-DefaultOutfitsAdam.dekcns.json',
    'Content/Paks/~mods/CustomNanosuitSystem/Cosmetics/DekCNS-DefaultOutfitsDrone.dekcns.json',
    'Content/Paks/~mods/CustomNanosuitSystem/Cosmetics/DekCNS-DefaultOutfitsEve.dekcns.json',
    'Content/Paks/~mods/CustomNanosuitSystem/Cosmetics/DekCNS-DefaultOutfitsLily.dekcns.json',
    'Content/Paks/~mods/CustomNanosuitSystem/Cosmetics/DekCNS-DefaultWeaponsTest.dekcns.json',
    'DNA',
    'DNA/DNA.dll',
    'DNA/DNA.schema.jsonc',
    'DNA/LICENSE.txt',
    'DNA/THIRD-PARTY-NOTICES.txt',
    'DNA/Core',
    'DNA/Core/ConfigMenu',
    'DNA/Core/ConfigMenu/config.schema.jsonc',
    'DNA/Core/ConfigMenu/ConfigMenu.dll',
    'DNA/Core/ConfigMenu/README.md',
    'DNA/Core/ConfigMenu/Prompts',
    'DNA/Core/ConfigMenu/Prompts/LICENSE.txt',
    'DNA/Core/ConfigMenu/Prompts/Keyboard',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/0_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/10_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/11_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/12_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/1_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/2_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/3_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/4_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/5_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/6_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/7_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/8_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/9_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Alt_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Arrow_Down_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Arrow_Left_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Arrow_Right_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Arrow_Up_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Asterisk_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/A_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Backspace_Alt_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Backspace_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Bracket_Left_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Bracket_Right_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/B_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Caps_Lock_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Command_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Ctrl_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/C_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Del_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/D_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/End_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Enter_Alt_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Enter_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Enter_Tall_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Esc_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/E_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/F10_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/F11_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/F12_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/F1_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/F2_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/F3_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/F4_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/F5_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/F6_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/F7_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/F8_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/F9_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/F_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/G_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Home_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/H_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Insert_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/I_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/J_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/K_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/L_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Mark_Left_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Mark_Right_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Minus_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Mouse_Left_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Mouse_Middle_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Mouse_Right_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Mouse_Simple_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/M_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Num_Lock_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/N_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/O_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Page_Down_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Page_Up_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Plus_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Plus_Tall_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Print_Screen_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/P_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Question_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Quote_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Q_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/R_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Semicolon_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Shift_Alt_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Shift_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Slash_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Space_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/S_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Tab_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Tilda_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/T_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/U_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/V_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Win_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/W_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/X_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Y_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/Keyboard/Z_Key_Dark.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Circle.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Cross.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Dpad.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Dpad_Down.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Dpad_Left.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Dpad_Right.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Dpad_Up.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_L1.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_L2.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Left_Stick.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Left_Stick_Click.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Microphone.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Options.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Options_Alt.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_R1.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_R2.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Right_Stick.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Right_Stick_Click.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Share.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Share_Alt.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Square.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Touch_Pad.png',
    'DNA/Core/ConfigMenu/Prompts/PlayStation/PS5_Triangle.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_A.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_B.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_Dpad.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_Dpad_Down.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_Dpad_Left.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_Dpad_Right.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_Dpad_Up.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_LB.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_Left_Stick.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_Left_Stick_Click.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_LT.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_Menu.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_RB.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_Right_Stick.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_Right_Stick_Click.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_RT.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_Share.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_View.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_X.png',
    'DNA/Core/ConfigMenu/Prompts/Xbox/XboxSeriesX_Y.png',
    'DNA/Core/FPSOverlay',
    'DNA/Core/FPSOverlay/config.schema.jsonc',
    'DNA/Core/FPSOverlay/FPSOverlay.dll',
    'DNA/Core/FPSOverlay/README.md',
    'DNA/Mods',
    'DNA/Mods/DekCNS',
    'DNA/Mods/DekCNS/config.schema.jsonc',
    'DNA/Mods/DekCNS/DekCNS.dll',
    'DNA/Mods/DekCNS/DekCNS_P.pak',
    'DNA/Mods/DekCNS/DekCNS_P.ucas',
    'DNA/Mods/DekCNS/DekCNS_P.utoc',
    'DNA/Mods/DekCNS/README.md',
    'DNA/Mods/DekCNS/Files',
    'DNA/Mods/DekCNS/Files/cursor.png',
    'DNA/Profiles',
    'DNA/Profiles/StellarBlade.Steam.json',
    'DNA/Mods/DekCNS/nexus_info.json',
  ];

  /// Carpetas de UE4SS que trae por defecto. Cualquier otra dentro de
  /// `ue4ss/Mods` es de otro mod (y por tanto UE4SS sigue haciendo falta).
  static const Set<String> _ue4ssStockModFolders = {
    'actordumpermod', 'bpml_genericfunctions', 'bpmodloadermod',
    'cheatmanagerenablermod', 'consolecommandsmod', 'consoleenablermod',
    'jsbluaprofilermod', 'keybinds', 'linetracemod',
    'shared', 'splitscreenmod',
    // El CNS antiguo y sus pruebas (se retiran en la migración).
    'dekcns', 'dekcns-tests',
  };

  /// Defaults que el CNS antiguo dejaba SUELTOS en `CustomNanosuitSystem/`.
  /// El nuevo los trae dentro de Cosmetics/ y Animations/, así que los viejos se
  /// apartan (a la copia de seguridad) para que no salgan duplicados.
  static const Set<String> _legacyLooseDefaultFiles = {
    'DekCNS-DefaultAccessories.dekcns.json',
    'DekCNS-DefaultEarrings.dekcns.json',
    'DekCNS-DefaultFaces.dekcns.json',
    'DekCNS-DefaultHairs.dekcns.json',
    'DekCNS-DefaultOutfits.dekcns.json',
    'DekCNS-DefaultOutfitsAdam.dekcns.json',
    'DekCNS-DefaultOutfitsDrone.dekcns.json',
    'DekCNS-DefaultOutfitsEve.dekcns.json',
    'DekCNS-DefaultOutfitsLily.dekcns.json',
    'DekCNS-DefaultWeaponsTest.dekcns.json',
    'DekCNS-Defaults.dekcns.json',
  };

  /// Página del CNS en Nexus (la misma que la app ya usa para reconocer sus
  /// carpetas por defecto). Se usa si el CNS instalado no guardó su nexusId.
  static const String cnsNexusId = '1496';

  // ---- Rutas -----------------------------------------------------------

  static String nativeCnsDir(String gameRootPath) =>
      p.join(gameRootPath, 'SB', 'DNA', 'Mods', 'DekCNS');

  static String _win64(String gameRootPath) =>
      p.join(gameRootPath, 'SB', 'Binaries', 'Win64');

  static String _legacyUe4ssDir(String gameRootPath) =>
      p.join(_win64(gameRootPath), 'ue4ss');

  static String _legacyCnsDir(String gameRootPath) =>
      p.join(_legacyUe4ssDir(gameRootPath), 'Mods', 'DekCNS');

  static String _cnsContentDir(String gameRootPath) => p.join(
      gameRootPath, 'SB', 'Content', 'Paks', '~mods', 'CustomNanosuitSystem');

  static String legacyCnsBackupRoot(String gameRootPath) =>
      p.join(_win64(gameRootPath), '_manager_metadata', '_cns_legacy_backup');

  // ---- Detección --------------------------------------------------------

  /// ¿Está instalado el CNS nuevo (nativo)?
  static bool isNativeCnsInstalled(String gameRootPath) {
    final dir = Directory(nativeCnsDir(gameRootPath));
    if (!dir.existsSync()) return false;
    for (final e in dir.listSync(followLinks: false)) {
      final n = p.basename(e.path).toLowerCase();
      if (e is File && n.startsWith('dekcns') && n.endsWith('.dll')) return true;
    }
    return false;
  }

  /// ¿Queda el CNS antiguo (UE4SS + LogicMods)?
  static bool isLegacyCnsInstalled(String gameRootPath) =>
      Directory(_legacyCnsDir(gameRootPath)).existsSync() ||
      File(p.join(gameRootPath, 'SB', 'Content', 'Paks', 'LogicMods',
              'DekCNS_P.pak'))
          .existsSync();

  /// Carpeta donde vive el nexus_info.json del CNS instalado.
  static String cnsInfoDir(String gameRootPath) =>
      isNativeCnsInstalled(gameRootPath)
          ? nativeCnsDir(gameRootPath)
          : _legacyUe4ssDir(gameRootPath);

  /// ¿[sbDir] (o una carpeta equivalente) es un paquete de CNS nativo?
  static Future<bool> isNativeCnsPackage(Directory sbDir) async {
    final dir = Directory(p.join(sbDir.path, 'DNA', 'Mods', 'DekCNS'));
    if (!await dir.exists()) return false;
    // DekCNS.dll, o (versiones futuras) cualquier DekCNS*.dll en esa carpeta.
    await for (final e in dir.list(followLinks: false)) {
      final n = p.basename(e.path).toLowerCase();
      if (e is File && n.startsWith('dekcns') && n.endsWith('.dll')) return true;
    }
    return false;
  }

  /// Busca, con poca profundidad, la carpeta que hace de "SB" en un paquete
  /// extraído: la propia raíz, `SB/`, o una carpeta envoltorio con `SB/` dentro.
  static Future<Directory?> findNativeCnsPackageRoot(Directory root,
      {int maxDepth = 3}) async {
    if (await isNativeCnsPackage(root)) return root;
    if (maxDepth <= 0) return null;
    // Primero la carpeta llamada SB (caso normal), luego el resto.
    final dirs = <Directory>[];
    try {
      await for (final e in root.list(followLinks: false)) {
        if (e is Directory) dirs.add(e);
      }
    } catch (_) {
      return null;
    }
    dirs.sort((a, b) {
      final aSb = p.basename(a.path).toUpperCase() == 'SB' ? 0 : 1;
      final bSb = p.basename(b.path).toUpperCase() == 'SB' ? 0 : 1;
      return aSb.compareTo(bSb);
    });
    for (final d in dirs) {
      final name = p.basename(d.path);
      if (name.startsWith('__') || name.startsWith('.')) continue;
      final found = await findNativeCnsPackageRoot(d, maxDepth: maxDepth - 1);
      if (found != null) return found;
    }
    return null;
  }

  // ---- Versión ----------------------------------------------------------

  static final RegExp _semverAnywhere =
      RegExp(r'(?<![\d.])v?(\d{1,3}\.\d{1,3}\.\d{1,3})(?!\.?\d)');

  static final RegExp _semverAtLineStart = RegExp(
      r'^[ \t]*[#\[\-*=]*[ \t]*(?:version[ \t]*)?v?(\d{1,3}\.\d{1,3}\.\d{1,3})(?!\.?\d)',
      caseSensitive: false,
      multiLine: true);

  /// Versión de un paquete CNS nativo. Orden: cns-changelog.txt (la mayor de
  /// sus encabezados) → versión del DekCNS.dll → "TO x.y.z" de cns-upgrade.txt.
  static Future<String?> getVersionFromNativeCnsPackage(
      Directory sourceSBDir) async {
    final roots = <Directory>{sourceSBDir, sourceSBDir.parent};
    for (final r in roots) {
      for (final name in const ['cns-changelog.txt', 'CHANGELOG.txt']) {
        final f = File(p.join(r.path, name));
        if (!await f.exists()) continue;
        try {
          final text = await f.readAsString();
          String? best;
          for (final m in _semverAtLineStart.allMatches(text)) {
            final v = m.group(1)!;
            if (best == null || VersionUtils.compareVersions(v, best) > 0) {
              best = v;
            }
          }
          if (best != null) return best;
          final any = _semverAnywhere.firstMatch(text);
          if (any != null) return any.group(1);
        } catch (_) {}
      }
    }

    final dllVersion = await _versionFromDll(File(
        p.join(sourceSBDir.path, 'DNA', 'Mods', 'DekCNS', 'DekCNS.dll')));
    if (dllVersion != null) return dllVersion;

    for (final r in roots) {
      final f = File(p.join(r.path, 'cns-upgrade.txt'));
      if (!await f.exists()) continue;
      try {
        final m = RegExp(r'\bTO\s+v?(\d{1,3}\.\d{1,3}\.\d{1,3})\b',
                caseSensitive: false)
            .firstMatch(await f.readAsString());
        if (m != null) return m.group(1);
      } catch (_) {}
    }
    return null;
  }

  /// Versión del CNS nativo ya instalado (para instalaciones hechas a mano que
  /// aún no tienen nexus_info.json).
  static Future<String?> getInstalledNativeCnsVersion(
          String gameRootPath) =>
      _versionFromDll(File(p.join(nativeCnsDir(gameRootPath), 'DekCNS.dll')));

  /// Lee ProductVersion / FileVersion del recurso de versión de una DLL
  /// (cadenas UTF-16 dentro del archivo). Devuelve "x.y.z" o null.
  static Future<String?> _versionFromDll(File dll) async {
    try {
      if (!await dll.exists()) return null;
      final bytes = await dll.readAsBytes();
      for (final key in const ['ProductVersion', 'FileVersion']) {
        final needle = <int>[];
        for (final c in key.codeUnits) {
          needle.add(c);
          needle.add(0);
        }
        var from = 0;
        while (true) {
          final idx = _indexOfBytes(bytes, needle, from);
          if (idx < 0) break;
          from = idx + needle.length;
          var pos = from;
          // Saltar el terminador y el relleno hasta el primer carácter.
          while (pos + 1 < bytes.length && bytes[pos] == 0 && bytes[pos + 1] == 0) {
            pos += 2;
          }
          while (pos < bytes.length && bytes[pos] == 0) {
            pos++;
          }
          final sb = StringBuffer();
          while (pos + 1 < bytes.length && sb.length < 40) {
            final lo = bytes[pos], hi = bytes[pos + 1];
            if (lo == 0 && hi == 0) break;
            sb.writeCharCode(lo | (hi << 8));
            pos += 2;
          }
          final m = _semverAnywhere.firstMatch(sb.toString());
          if (m != null) return m.group(1);
          final four = RegExp(r'(\d{1,3}\.\d{1,3}\.\d{1,3})\.\d+')
              .firstMatch(sb.toString());
          if (four != null) return four.group(1);
        }
      }
    } catch (_) {}
    return null;
  }

  static int _indexOfBytes(List<int> data, List<int> pattern, int start) {
    final last = data.length - pattern.length;
    final first = pattern[0];
    for (var i = start; i <= last; i++) {
      if (data[i] != first) continue;
      var ok = true;
      for (var j = 1; j < pattern.length; j++) {
        if (data[i + j] != pattern[j]) {
          ok = false;
          break;
        }
      }
      if (ok) return i;
    }
    return -1;
  }

  // ---- Manifiesto -------------------------------------------------------

  static bool _isNativeManifest(List<String> paths) =>
      paths.any((e) => e.startsWith('DNA/'));

  static File _cnsManifestFile(String gameRootPath) => File(p.join(
      _win64(gameRootPath), '_manager_metadata', 'cns_manifest.json'));

  /// Versión del CNS cuya lista de archivos está incluida en la app
  /// ([nativeCnsManifestPaths]). Solo una instalación hecha a mano de ESTA
  /// versión se puede adoptar con un método de desinstalación fiable.
  static const String adoptableNativeVersion = '3.1.0';

  /// Si el CNS nativo está instalado (p. ej. a mano, siguiendo cns-upgrade.txt)
  /// pero no hay manifiesto, o es el del CNS antiguo, escribe el correcto. Si
  /// además es la versión conocida y no hay recibo, crea el recibo (método de
  /// desinstalación). Devuelve true si cambió algo.
  static Future<bool> reconcileNativeCnsManifest(String gameRootPath) async {
    if (!isNativeCnsInstalled(gameRootPath)) return false;
    var changed = false;

    final f = _cnsManifestFile(gameRootPath);
    var manifestOk = false;
    if (await f.exists()) {
      try {
        final cur = List<String>.from(json.decode(await f.readAsString()));
        manifestOk = _isNativeManifest(cur);
      } catch (_) {}
    }
    if (!manifestOk) {
      await f.parent.create(recursive: true);
      await f.writeAsString(json.encode(nativeCnsManifestPaths));
      changed = true;
    }

    if (!await _receiptFile(gameRootPath).exists()) {
      final v = await getInstalledNativeCnsVersion(gameRootPath);
      if (v == adoptableNativeVersion) {
        final r = await _receiptFromNativeManifest(gameRootPath);
        if (r != null) {
          await _saveReceipt(
            gameRootPath,
            InstallReceipt(
              version: v,
              owned: r.owned,
              createdDirs: r.createdDirs,
              overwritten: r.overwritten,
              containers: r.containers,
              fingerprint: await _cnsFingerprint(gameRootPath),
              adopted: true,
            ),
          );
          changed = true;
        }
      }
    }
    return changed;
  }

  /// Huella de la DLL principal del CNS instalado: "tamaño:hash" (FNV-1a).
  static Future<String?> _cnsFingerprint(String gameRootPath) async {
    try {
      final dir = Directory(nativeCnsDir(gameRootPath));
      if (!await dir.exists()) return null;
      File? dll;
      await for (final e in dir.list(followLinks: false)) {
        final n = p.basename(e.path).toLowerCase();
        if (e is File && n.startsWith('dekcns') && n.endsWith('.dll')) {
          dll = e;
          break;
        }
      }
      if (dll == null) return null;
      final bytes = await dll.readAsBytes();
      var h = 0x811C9DC5;
      for (final b in bytes) {
        h = ((h ^ b) * 0x01000193) & 0xFFFFFFFF;
      }
      return '${bytes.length}:${h.toRadixString(16)}';
    } catch (_) {
      return null;
    }
  }

  static Future<bool> _receiptMatchesInstalled(
      String gameRootPath, InstallReceipt r) async {
    if (r.fingerprint == null) return false;
    return (await _cnsFingerprint(gameRootPath)) == r.fingerprint;
  }

  /// ¿Hay un método de desinstalación que corresponda al CNS instalado?
  ///  - CNS nuevo: hace falta un recibo cuya huella coincida con la DLL actual.
  ///  - CNS antiguo (UE4SS): basta su manifiesto.
  static Future<bool> canUninstallCns(String gameRootPath) async {
    try {
      if (isNativeCnsInstalled(gameRootPath)) {
        final r = await _loadReceipt(gameRootPath);
        return r != null && await _receiptMatchesInstalled(gameRootPath, r);
      }
      return await _cnsManifestFile(gameRootPath).exists();
    } catch (_) {
      return false;
    }
  }

  // ---- Migración desde el CNS antiguo -----------------------------------

  /// ¿Hay otros mods que dependan de UE4SS? Criterio conservador: si hay
  /// CUALQUIER duda, UE4SS se conserva.
  static Future<bool> ue4ssHasOtherUsers(String gameRootPath) async {
    final win64 = _win64(gameRootPath);
    final ue4ss = Directory(_legacyUe4ssDir(gameRootPath));
    // Solo se retira si es la instalación estándar (dwmapi.dll + UE4SS.dll).
    if (!await File(p.join(win64, 'dwmapi.dll')).exists() ||
        !await File(p.join(ue4ss.path, 'UE4SS.dll')).exists()) {
      return true;
    }
    // Otros mods logic: BPModLoaderMod carga lo que haya en LogicMods.
    final logic = Directory(p.join(gameRootPath, 'SB', 'Content', 'Paks', 'LogicMods'));
    if (await logic.exists()) {
      await for (final e in logic.list(followLinks: false)) {
        final n = p.basename(e.path).toLowerCase();
        if (e is File && n.startsWith('dekcns_p.')) continue;
        return true;
      }
    }
    // Mods de scripts (o cualquier carpeta que no sea de las de fábrica).
    final mods = Directory(p.join(ue4ss.path, 'Mods'));
    if (await mods.exists()) {
      await for (final e in mods.list(followLinks: false)) {
        if (e is Directory &&
            !_ue4ssStockModFolders.contains(p.basename(e.path).toLowerCase())) {
          return true;
        }
      }
    }
    return false;
  }

  static Future<void> _moveEntity(
      String from, String to, List<List<String>> journal) async {
    final type = await FileSystemEntity.type(from, followLinks: false);
    if (type == FileSystemEntityType.notFound) return;
    await Directory(p.dirname(to)).create(recursive: true);
    if (type == FileSystemEntityType.directory) {
      if (await Directory(to).exists()) {
        await Directory(to).delete(recursive: true);
      }
      try {
        await Directory(from).rename(to);
      } on FileSystemException {
        await FileManagerService.copyDirectory(
            Directory(from), await Directory(to).create(recursive: true));
        await Directory(from).delete(recursive: true);
      }
    } else {
      if (await File(to).exists()) await File(to).delete();
      try {
        await File(from).rename(to);
      } on FileSystemException {
        await File(from).copy(to);
        await File(from).delete();
      }
    }
    journal.add([from, to]);
  }

  static Future<void> _undoMoves(List<List<String>> journal) async {
    for (final m in journal.reversed) {
      try {
        // Si lo apartado era una carpeta y el destino original se recreó, se
        // borra lo recreado antes de devolver lo guardado.
        await _moveEntity(m[1], m[0], <List<String>>[]);
      } catch (e) {
        print('No se pudo restaurar ${m[0]}: $e');
      }
    }
  }

  /// Aparta (mueve a una copia de seguridad) el CNS antiguo según PARTE A de
  /// cns-upgrade.txt. Registra cada movimiento en [journal] para poder deshacer.
  /// Devuelve las notas para mostrar al usuario y el nexus_info.json antiguo.
  static Future<_LegacyRetireReport> _retireLegacyCns(
    String gameRootPath,
    String backupDir,
    List<List<String>> journal,
  ) async {
    final win64 = _win64(gameRootPath);
    final ue4ssDir = _legacyUe4ssDir(gameRootPath);
    final report = _LegacyRetireReport();

    // Datos de Nexus del CNS antiguo (se migran al nuevo nexus_info.json).
    final oldInfo = File(p.join(ue4ssDir, 'nexus_info.json'));
    if (await oldInfo.exists()) {
      try {
        final d = json.decode(await oldInfo.readAsString());
        if (d is Map) report.oldNexusInfo = Map<String, dynamic>.from(d);
      } catch (_) {}
    }

    final removeUe4ss = !await ue4ssHasOtherUsers(gameRootPath);

    // A1: scripts de UE4SS.
    for (final n in const ['DekCNS', 'DekCNS-Tests']) {
      await _moveEntity(p.join(ue4ssDir, 'Mods', n), p.join(backupDir, 'ue4ss_Mods', n), journal);
    }
    // A2: content pack en LogicMods.
    final logicDir = p.join(gameRootPath, 'SB', 'Content', 'Paks', 'LogicMods');
    for (final ext in const ['pak', 'utoc', 'ucas']) {
      await _moveEntity(p.join(logicDir, 'DekCNS_P.$ext'), p.join(backupDir, 'LogicMods', 'DekCNS_P.$ext'), journal);
    }
    try {
      final l = Directory(logicDir);
      if (await l.exists() && await l.list().isEmpty) await l.delete();
    } catch (_) {}

    if (await oldInfo.exists()) {
      await _moveEntity(oldInfo.path, p.join(backupDir, 'ue4ss', 'nexus_info.json'), journal);
    }

    // A3: UE4SS.
    if (removeUe4ss) {
      await _moveEntity(p.join(win64, 'dwmapi.dll'), p.join(backupDir, 'Win64', 'dwmapi.dll'), journal);
      await _moveEntity(ue4ssDir, p.join(backupDir, 'Win64', 'ue4ss'), journal);
      final m = File(p.join(win64, '_manager_metadata', 'ue4ss_manifest.json'));
      if (await m.exists()) {
        await _moveEntity(m.path, p.join(backupDir, 'ue4ss_manifest.json'), journal);
      }
      report.ue4ssRemoved = true;
    } else {
      report.ue4ssKept = true;
      await _disableDekCnsInUe4ssModList(ue4ssDir);
    }

    // Los defaults sueltos del CNS antiguo (los nuevos van en Cosmetics/).
    final content = _cnsContentDir(gameRootPath);
    for (final n in _legacyLooseDefaultFiles) {
      final f = p.join(content, n);
      if (await File(f).exists()) {
        await _moveEntity(f, p.join(backupDir, 'CustomNanosuitSystem', n), journal);
        report.looseDefaultsMoved++;
      }
    }
    return report;
  }

  /// `DekCNS : 1` -> `DekCNS : 0` en mods.txt (y mods_enabled en mods.json).
  static Future<void> _disableDekCnsInUe4ssModList(String ue4ssDir) async {
    try {
      final txt = File(p.join(ue4ssDir, 'Mods', 'mods.txt'));
      if (await txt.exists()) {
        final src = await txt.readAsString();
        final out = src.replaceAllMapped(
          RegExp(r'^([ \t]*DekCNS[ \t]*:[ \t]*)1', multiLine: true),
          (m) => '${m.group(1)}0',
        );
        if (out != src) await txt.writeAsString(out);
      }
    } catch (e) {
      print('No se pudo editar mods.txt: $e');
    }
    try {
      final js = File(p.join(ue4ssDir, 'Mods', 'mods.json'));
      if (await js.exists()) {
        final d = json.decode(await js.readAsString());
        if (d is List) {
          var changed = false;
          for (final e in d) {
            if (e is Map && e['mod_name'] == 'DekCNS' && e['mod_enabled'] != false) {
              e['mod_enabled'] = false;
              changed = true;
            }
          }
          if (changed) await js.writeAsString(const JsonEncoder.withIndent('    ').convert(d));
        }
      }
    } catch (e) {
      print('No se pudo editar mods.json: $e');
    }
  }

  /// Instala el CNS nativo (con o sin CNS antiguo previo). Mientras instala
  /// APRENDE qué hace (qué archivos añade, cuáles sobrescribe, qué carpetas
  /// crea) y lo guarda en un recibo, que luego usa el desinstalador.
  /// Si algo falla, el CNS antiguo vuelve a su sitio. No toca datos del usuario.
  static Future<CnsInstallReport> installNativeCns({
    required Directory sourceSBDir,
    required String gameRootPath,
    String? version,
    Map<String, dynamic>? nexusInfo,
  }) async {
    final sbRoot = p.join(gameRootPath, 'SB');
    final metadataDir = Directory(p.join(_win64(gameRootPath), '_manager_metadata'));
    await metadataDir.create(recursive: true);
    final manifestFile = _cnsManifestFile(gameRootPath);

    final journal = <List<String>>[];
    final report = CnsInstallReport(version: version);
    Map<String, dynamic>? migratedInfo;

    // Recibo anterior (si ya había un CNS nuevo gestionado por la app).
    final oldReceipt = await _loadReceipt(gameRootPath) ??
        await _receiptFromNativeManifest(gameRootPath);

    final pkgRels = await generateInstallManifest(sourceSBDir, sourceSBDir.path);
    pkgRels.sort((a, b) => '/'.allMatches(a).length.compareTo('/'.allMatches(b).length));

    final newOwned = <String>{};
    final newCreatedDirs = <String>{...?oldReceipt?.createdDirs};
    final newOverwritten = <String>{...?oldReceipt?.overwritten};
    final originalsDir = _receiptOriginalsDir(gameRootPath);

    try {
      // 1) Retirar el CNS antiguo, si lo hay.
      final legacyPresent = isLegacyCnsInstalled(gameRootPath) ||
          await Directory(p.join(_legacyUe4ssDir(gameRootPath), 'Mods', 'DekCNS-Tests')).exists();
      final backupRoot = legacyCnsBackupRoot(gameRootPath);
      if (legacyPresent) {
        // Solo se conserva la copia más reciente.
        final oldBackup = Directory(backupRoot);
        if (await oldBackup.exists()) await oldBackup.delete(recursive: true);
        final r = await _retireLegacyCns(gameRootPath, backupRoot, journal);
        migratedInfo = r.oldNexusInfo;
        report.migratedFromLegacy = true;
        report.ue4ssRemoved = r.ue4ssRemoved;
        report.ue4ssKept = r.ue4ssKept;
        report.looseDefaultsMoved = r.looseDefaultsMoved;
        report.backupPath = backupRoot;
      }

      // 2) Defaults sueltos que coinciden con los del paquete nuevo (p. ej. una
      //    instalación a mano a medias): se apartan para evitar duplicados.
      final pkgContent = Directory(p.join(sourceSBDir.path, 'Content', 'Paks', '~mods', 'CustomNanosuitSystem'));
      final contentDir = _cnsContentDir(gameRootPath);
      if (await pkgContent.exists()) {
        for (final sub in const ['Cosmetics', 'Animations']) {
          final subDir = Directory(p.join(pkgContent.path, sub));
          if (!await subDir.exists()) continue;
          await for (final e in subDir.list(followLinks: false)) {
            if (e is! File) continue;
            final name = p.basename(e.path);
            final loose = p.join(contentDir, name);
            if (await File(loose).exists()) {
              await _moveEntity(loose, p.join(backupRoot, 'CustomNanosuitSystem', name), journal);
              report.looseDefaultsMoved++;
              report.backupPath ??= backupRoot;
            }
          }
        }
      }

      // 3) APRENDER: qué añade, qué sobrescribe y qué carpetas crea.
      for (final rel in pkgRels) {
        final src = p.join(sourceSBDir.path, rel);
        final dest = p.join(sbRoot, rel);
        final srcType = await FileSystemEntity.type(src, followLinks: false);
        if (srcType == FileSystemEntityType.directory) {
          if (!await Directory(dest).exists()) newCreatedDirs.add(rel);
          continue;
        }
        if (srcType != FileSystemEntityType.file) continue;

        if (!await File(dest).exists()) {
          newOwned.add(rel);
        } else if (oldReceipt?.owned.contains(rel) == true ||
            newOverwritten.contains(rel)) {
          newOwned.add(rel); // ya era nuestro (actualización)
        } else if (await _sameContent(File(src), File(dest))) {
          // Idéntico y ya estaba: es de otro (o de una instalación a mano que
          // no se adoptó). No se reclama: no se borrará al desinstalar.
        } else {
          // Existía con otro contenido: se guarda el original para devolverlo.
          final keep = File(p.join(originalsDir, rel));
          await keep.parent.create(recursive: true);
          await File(dest).copy(keep.path);
          newOverwritten.add(rel);
          newOwned.add(rel);
        }
      }

      // 4) Copiar el paquete encima de SB (DNA + CNS + defaults).
      await FileManagerService.copyDirectory(sourceSBDir, Directory(sbRoot));
    } catch (e) {
      await _undoMoves(journal);
      rethrow;
    }

    // 5) nexus_info.json del CNS (versión + datos de Nexus migrados).
    const infoRel = 'DNA/Mods/DekCNS/nexus_info.json';
    try {
      final infoFile = File(p.join(nativeCnsDir(gameRootPath), 'nexus_info.json'));
      Map<String, dynamic> data = {};
      final existed = await infoFile.exists();
      if (existed) {
        try {
          final d = json.decode(await infoFile.readAsString());
          if (d is Map) data = Map<String, dynamic>.from(d);
        } catch (_) {}
      } else if (migratedInfo != null) {
        data = Map<String, dynamic>.from(migratedInfo);
      }
      if (nexusInfo != null) {
        nexusInfo.forEach((k, v) {
          if (v != null) data[k] = v;
        });
      }
      data['displayName'] ??= 'Custom Nanosuit System';
      if (version != null) data['installedVersion'] = version;
      data['installDate'] = DateTime.now().toIso8601String();
      await infoFile.writeAsString(const JsonEncoder.withIndent('  ').convert(data));
      newOwned.add(infoRel); // lo escribe la app: se quita al desinstalar
    } catch (e) {
      print('No se pudo escribir nexus_info.json del CNS: $e');
    }

    // 6) APRENDER al actualizar: lo que la versión anterior instaló y la nueva
    //    ya no trae queda obsoleto; se aparta (no se borra) para no dejar restos.
    if (oldReceipt != null) {
      final stale = oldReceipt.owned.difference(newOwned);
      for (final rel in stale) {
        try {
          await _moveEntity(
            p.join(sbRoot, rel),
            p.join(legacyCnsBackupRoot(gameRootPath), 'obsolete', rel),
            <List<String>>[],
          );
          report.backupPath ??= legacyCnsBackupRoot(gameRootPath);
        } catch (e) {
          print('No se pudo apartar el archivo obsoleto $rel: $e');
        }
      }
    }

    // 7) Registrar la instalación: recibo (lo aprendido) + manifiesto (compat.).
    final receipt = InstallReceipt(
      version: version ?? oldReceipt?.version,
      owned: newOwned,
      createdDirs: newCreatedDirs,
      overwritten: newOverwritten,
      containers: _learnContainers(pkgRels),
      fingerprint: await _cnsFingerprint(gameRootPath),
    );
    await _saveReceipt(gameRootPath, receipt);
    final manifest = <String>{...newCreatedDirs, ...newOwned}.toList()
      ..sort((a, b) => '/'.allMatches(a).length.compareTo('/'.allMatches(b).length));
    await manifestFile.writeAsString(json.encode(manifest));
    return report;
  }

  // ---- Recibos: lo aprendido de la instalación ---------------------------

  static File _receiptFile(String gameRootPath) => File(p.join(
      _win64(gameRootPath), '_manager_metadata', 'cns_receipt.json'));

  static String _receiptOriginalsDir(String gameRootPath) => p.join(
      _win64(gameRootPath), '_manager_metadata', 'cns_originals');

  static Future<InstallReceipt?> _loadReceipt(String gameRootPath) async {
    try {
      final f = _receiptFile(gameRootPath);
      if (!await f.exists()) return null;
      return InstallReceipt.fromJson(json.decode(await f.readAsString()));
    } catch (_) {
      return null;
    }
  }

  static Future<void> _saveReceipt(String gameRootPath, InstallReceipt r) async {
    final f = _receiptFile(gameRootPath);
    await f.parent.create(recursive: true);
    await f.writeAsString(const JsonEncoder.withIndent('  ').convert(r.toJson()));
  }

  /// ¿Hay un recibo del CNS (instalado por esta app)?
  static Future<bool> hasInstallReceipt(String gameRootPath) =>
      _receiptFile(gameRootPath).exists();

  /// Para instalaciones adoptadas (hechas a mano): se construye un recibo a
  /// partir del manifiesto nativo, mirando lo que hay en disco.
  static Future<InstallReceipt?> _receiptFromNativeManifest(
      String gameRootPath) async {
    try {
      final f = _cnsManifestFile(gameRootPath);
      if (!await f.exists()) return null;
      final paths = List<String>.from(json.decode(await f.readAsString()));
      if (!_isNativeManifest(paths)) return null;
      final sb = p.join(gameRootPath, 'SB');
      final owned = <String>{};
      final dirs = <String>{};
      for (final rel in paths) {
        final type = await FileSystemEntity.type(p.join(sb, rel), followLinks: false);
        if (type == FileSystemEntityType.file) owned.add(rel);
        if (type == FileSystemEntityType.directory) dirs.add(rel);
      }
      return InstallReceipt(
        owned: owned,
        createdDirs: dirs,
        overwritten: <String>{},
        containers: _learnContainers(paths),
      );
    } catch (_) {
      return null;
    }
  }

  /// Aprende, de la estructura del paquete, dónde viven los "plugins": una
  /// carpeta `Mods` con subcarpetas (p. ej. `DNA/Mods/DekCNS`). Lo que queda
  /// fuera de los plugins (y de `Content/`) es el marco común (loader, DNA).
  static List<Map<String, dynamic>> _learnContainers(List<String> rels) {
    final map = <String, Set<String>>{};
    for (final rel in rels) {
      final seg = rel.split('/');
      for (var i = 0; i + 1 < seg.length; i++) {
        if (seg[i].toLowerCase() == 'mods' && i > 0) {
          map.putIfAbsent(seg.sublist(0, i + 1).join('/'), () => <String>{}).add(seg[i + 1]);
          break;
        }
      }
    }
    return map.entries
        .map((e) => {'dir': e.key, 'plugins': e.value.toList()..sort()})
        .toList();
  }

  static Future<bool> _sameContent(File a, File b) async {
    try {
      if (await a.length() != await b.length()) return false;
      final x = await a.readAsBytes();
      final y = await b.readAsBytes();
      for (var i = 0; i < x.length; i++) {
        if (x[i] != y[i]) return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Desinstala usando SOLO lo que la instalación registró: borra lo que añadió,
  /// devuelve los originales que sobrescribió y quita las carpetas que creó (si
  /// quedan vacías). Si otros plugins usan el marco común (p. ej. DNA), se
  /// conserva. Nunca toca nada que no esté en el recibo (datos del usuario).
  static Future<CoreUninstallReport> _uninstallFromReceipt(
      String gameRootPath, InstallReceipt r) async {
    final report = CoreUninstallReport();
    final sb = p.join(gameRootPath, 'SB');

    // ¿Hay plugins ajenos que dependan del marco común?
    var keepFramework = false;
    final pluginPrefixes = <String>[];
    for (final c in r.containers) {
      final dir = (c['dir'] ?? '').toString();
      final plugins = <String>{
        for (final x in (c['plugins'] as List? ?? const [])) x.toString().toLowerCase(),
      };
      for (final x in plugins) {
        pluginPrefixes.add('${dir.toLowerCase()}/$x');
      }
      final d = Directory(p.join(sb, dir));
      if (await d.exists()) {
        await for (final e in d.list(followLinks: false)) {
          if (e is Directory && !plugins.contains(p.basename(e.path).toLowerCase())) {
            keepFramework = true;
          }
        }
      }
    }
    bool pluginScope(String rel) {
      final l = rel.toLowerCase();
      if (l.startsWith('content/')) return true;
      return pluginPrefixes.any((x) => l == x || l.startsWith('$x/'));
    }

    final toRemove = r.owned.where((rel) => !keepFramework || pluginScope(rel)).toList()
      ..sort((a, b) => '/'.allMatches(b).length.compareTo('/'.allMatches(a).length));
    final originals = _receiptOriginalsDir(gameRootPath);

    for (final rel in toRemove) {
      final dest = File(p.join(sb, rel));
      try {
        if (await dest.exists()) await dest.delete();
        report.removed++;
        if (r.overwritten.contains(rel)) {
          final orig = File(p.join(originals, rel));
          if (await orig.exists()) {
            await dest.parent.create(recursive: true);
            await orig.copy(dest.path);
            report.restored++;
          }
        }
      } catch (e) {
        print('No se pudo quitar $rel: $e');
      }
    }

    // Carpetas creadas por la instalación: de la más profunda a la más
    // superficial, solo si han quedado vacías.
    final dirs = r.createdDirs.toList()
      ..sort((a, b) => '/'.allMatches(b).length.compareTo('/'.allMatches(a).length));
    for (final rel in dirs) {
      try {
        final d = Directory(p.join(sb, rel));
        if (await d.exists() && await d.list().isEmpty) await d.delete();
      } catch (_) {}
    }

    report.keptSharedFramework = keepFramework;
    report.userDataKept = await Directory(p.join(sb, 'DNA', 'Saved')).exists();

    // Limpieza de registros.
    try {
      await _receiptFile(gameRootPath).delete();
    } catch (_) {}
    try {
      final o = Directory(originals);
      if (await o.exists()) await o.delete(recursive: true);
    } catch (_) {}
    try {
      final m = _cnsManifestFile(gameRootPath);
      if (await m.exists()) await m.delete();
    } catch (_) {}
    return report;
  }

  // ---- Desinstalación del CNS nativo ------------------------------------

  static Future<List<String>> generateInstallManifest(Directory sourceDir, String basePath) async {
    final List<String> paths = [];
    await for (final entity in sourceDir.list(recursive: true, followLinks: false)) {
      final relativePath = p.relative(entity.path, from: basePath);
      paths.add(relativePath.replaceAll(r'\', '/'));
    }
    return paths;
  }

  static Future<String?> getVersionFromCnsPackage(Directory sourceSBDir) async {
    try {
      final luaFile = File(
        p.join(sourceSBDir.path, 'Binaries', 'Win64', 'ue4ss', 'Mods', 'DekCNS', 'Scripts', 'main.lua'),
      );
      if (await luaFile.exists()) {
        final content = await luaFile.readAsString();
        final regex = RegExp(r'local CNS_Version = "(.+)"');
        final match = regex.firstMatch(content);
        if (match != null && match.group(1) != null) {
          return match.group(1);
        }
      }
    } catch (e) {
      print("No se pudo leer la versión del paquete CNS: $e");
    }
    return null;
  }

  /// Desinstala UE4SS (por manifiesto) o el CNS. El CNS nuevo se desinstala con
  /// el recibo que dejó su instalación; el antiguo, con su manifiesto.
  static Future<CoreUninstallReport?> uninstallCoreComponent({
    required bool isUe4ss,
    required String gameRootPath,
  }) async {
    if (!isUe4ss) {
      final receipt = await _loadReceipt(gameRootPath);
      if (receipt != null) {
        if (!await _receiptMatchesInstalled(gameRootPath, receipt)) {
          throw const CnsUninstallMethodMismatchException();
        }
        return _uninstallFromReceipt(gameRootPath, receipt);
      }
      // CNS nuevo sin recibo: no se sabe qué instaló -> no se adivina.
      if (isNativeCnsInstalled(gameRootPath)) {
        throw const CnsUninstallMethodMismatchException();
      }
    }

    final manifestName = isUe4ss ? 'ue4ss_manifest.json' : 'cns_manifest.json';
    final manifestFile = File(
      p.join(gameRootPath, 'SB', 'Binaries', 'Win64', '_manager_metadata', manifestName),
    );

    if (!await manifestFile.exists()) {
      throw InstallManifestNotFoundException();
    }

    final content = await manifestFile.readAsString();
    final List<String> relativePaths = List<String>.from(json.decode(content));

    final String baseDeletePath = isUe4ss
        ? p.join(gameRootPath, 'SB', 'Binaries', 'Win64')
        : p.join(gameRootPath, 'SB');

    for (final relativePath in relativePaths.reversed) {
      final fullPath = p.join(baseDeletePath, relativePath);
      try {
        final entityType = await FileSystemEntity.type(fullPath, followLinks: false);
        if (entityType == FileSystemEntityType.file) {
          await File(fullPath).delete();
        } else if (entityType == FileSystemEntityType.directory) {
          await Directory(fullPath).delete();
        }
      } catch (e) {
        print("Could not delete entity $fullPath: $e");
      }
    }

    await manifestFile.delete();
    return null;
  }

  static Future<void> installUE4SS({
    required Directory sourceDir,
    required String gameRootPath,
  }) async {
    final manifestDir = Directory(p.join(gameRootPath, 'SB', 'Binaries', 'Win64', '_manager_metadata'));
    if (!await manifestDir.exists()) await manifestDir.create(recursive: true);
    final manifestFile = File(p.join(manifestDir.path, 'ue4ss_manifest.json'));

    final newPaths = await generateInstallManifest(sourceDir, sourceDir.path);
    Set<String> finalPaths = newPaths.toSet();
    
    if (await manifestFile.exists()) {
      try {
        final oldContent = await manifestFile.readAsString();
        finalPaths.addAll(List<String>.from(json.decode(oldContent)));
      } catch (e) {
        print("No se pudo leer el manifiesto antiguo de UE4SS, será reemplazado. Error: $e");
      }
    }

    await manifestFile.writeAsString(json.encode(finalPaths.toList()));

    final destinationDir = Directory(p.join(gameRootPath, 'SB', 'Binaries', 'Win64'));
    await FileManagerService.copyDirectory(sourceDir, destinationDir);
  }

  static Future<void> installCNS({
    required Directory sourceSBDir,
    required String gameRootPath,
  }) async {
    final manifestDir = Directory(p.join(gameRootPath, 'SB', 'Binaries', 'Win64', '_manager_metadata'));
    if (!await manifestDir.exists()) await manifestDir.create(recursive: true);
    final manifestFile = File(p.join(manifestDir.path, 'cns_manifest.json'));

    final newPaths = await generateInstallManifest(sourceSBDir, sourceSBDir.path);
    Set<String> finalPaths = newPaths.toSet();
    
    if (await manifestFile.exists()) {
      try {
        final oldContent = await manifestFile.readAsString();
        finalPaths.addAll(List<String>.from(json.decode(oldContent)));
      } catch (e) {
        print("No se pudo leer el manifiesto antiguo de CNS, será reemplazado. Error: $e");
      }
    }

    await manifestFile.writeAsString(json.encode(finalPaths.toList()));

    final destinationSBDir = Directory(p.join(gameRootPath, 'SB'));
    await FileManagerService.copyDirectory(sourceSBDir, destinationSBDir);
  }

  // ---------------------------------------------------------------------------
  //  Apartar / restaurar componentes (usado por "Reparar inicio del juego")
  //  Los archivos NO se borran: se MUEVEN a una carpeta de respaldo y luego se
  //  devuelven a su sitio, junto con su manifiesto de instalación.
  // ---------------------------------------------------------------------------

  static String repairBackupPath(String gameRootPath) => p.join(
        gameRootPath, 'SB', 'Binaries', 'Win64', '_manager_metadata', '_repair_backup');

  static File _repairJournalFile(String gameRootPath) =>
      File(p.join(repairBackupPath(gameRootPath), 'journal.json'));

  static String _coreBaseDir(bool isUe4ss, String gameRootPath) => isUe4ss
      ? p.join(gameRootPath, 'SB', 'Binaries', 'Win64')
      : p.join(gameRootPath, 'SB');

  static File _coreManifestFile(bool isUe4ss, String gameRootPath) => File(
        p.join(
          gameRootPath, 'SB', 'Binaries', 'Win64', '_manager_metadata',
          isUe4ss ? 'ue4ss_manifest.json' : 'cns_manifest.json',
        ),
      );

  static String _stashName(bool isUe4ss) => isUe4ss ? 'ue4ss' : 'cns';

  /// Mueve un archivo (rename; si falla, copia + borra). Sobrescribe el destino.
  static Future<void> _moveFile(File src, String destPath) async {
    await Directory(p.dirname(destPath)).create(recursive: true);
    final dest = File(destPath);
    if (await dest.exists()) await dest.delete();
    try {
      await src.rename(destPath);
    } on FileSystemException {
      await src.copy(destPath);
      await src.delete();
    }
  }

  /// Crea la marca que indica "hay una reparación en curso". Si la app se
  /// cierra a mitad, en el siguiente inicio se recuperan los archivos.
  static Future<void> beginRepairJournal(String gameRootPath) async {
    final journal = _repairJournalFile(gameRootPath);
    await journal.parent.create(recursive: true);
    await journal.writeAsString(
      json.encode({'startedAt': DateTime.now().toIso8601String()}),
    );
  }

  static Future<bool> hasPendingRepair(String gameRootPath) =>
      _repairJournalFile(gameRootPath).exists();

  /// Desinstala un componente guardando sus archivos para reinstalarlo luego.
  /// Devuelve false si el componente no estaba instalado (no hay nada que hacer).
  static Future<bool> stashCoreComponent({
    required bool isUe4ss,
    required String gameRootPath,
  }) async {
    final manifestFile = _coreManifestFile(isUe4ss, gameRootPath);
    if (!await manifestFile.exists()) return false;

    final relativePaths = List<String>.from(
      json.decode(await manifestFile.readAsString()),
    );

    final stashDir = p.join(repairBackupPath(gameRootPath), _stashName(isUe4ss));
    final filesDir = p.join(stashDir, 'files');
    await Directory(filesDir).create(recursive: true);
    // El manifiesto se guarda ANTES de mover nada.
    await manifestFile.copy(p.join(stashDir, 'manifest.json'));

    final baseDir = _coreBaseDir(isUe4ss, gameRootPath);

    // 1) Mover los archivos al respaldo.
    for (final rel in relativePaths) {
      final fullPath = p.join(baseDir, rel);
      final type = await FileSystemEntity.type(fullPath, followLinks: false);
      if (type == FileSystemEntityType.file) {
        await _moveFile(File(fullPath), p.join(filesDir, rel));
      }
    }

    // 2) Quitar las carpetas que hayan quedado vacías (de la más profunda a la
    //    más superficial). Si una carpeta aún tiene archivos de otros mods,
    //    simplemente no se borra.
    for (final rel in relativePaths.reversed) {
      final fullPath = p.join(baseDir, rel);
      try {
        final type = await FileSystemEntity.type(fullPath, followLinks: false);
        if (type == FileSystemEntityType.directory) {
          await Directory(fullPath).delete();
        }
      } catch (_) {}
    }

    await manifestFile.delete();
    return true;
  }

  /// Devuelve a su sitio los archivos apartados con [stashCoreComponent] y
  /// restaura el manifiesto. Devuelve false si no había nada apartado.
  static Future<bool> restoreStashedComponent({
    required bool isUe4ss,
    required String gameRootPath,
  }) async {
    final stashDir = Directory(
      p.join(repairBackupPath(gameRootPath), _stashName(isUe4ss)),
    );
    if (!await stashDir.exists()) return false;

    final baseDir = _coreBaseDir(isUe4ss, gameRootPath);
    final filesDir = Directory(p.join(stashDir.path, 'files'));

    if (await filesDir.exists()) {
      final files = await filesDir
          .list(recursive: true, followLinks: false)
          .where((e) => e is File)
          .toList();
      for (final entity in files) {
        final rel = p.relative(entity.path, from: filesDir.path);
        await _moveFile(entity as File, p.join(baseDir, rel));
      }
    }

    final stashedManifest = File(p.join(stashDir.path, 'manifest.json'));
    if (await stashedManifest.exists()) {
      final dest = _coreManifestFile(isUe4ss, gameRootPath);
      await dest.parent.create(recursive: true);
      await stashedManifest.copy(dest.path);
    }

    await stashDir.delete(recursive: true);
    return true;
  }

  /// Borra la carpeta de respaldo y la marca de reparación en curso.
  static Future<void> cleanupRepairBackup(String gameRootPath) async {
    final dir = Directory(repairBackupPath(gameRootPath));
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  /// Recupera una reparación interrumpida: devuelve UE4SS y CNS a su sitio.
  static Future<void> recoverPendingRepair(String gameRootPath) async {
    await restoreStashedComponent(isUe4ss: true, gameRootPath: gameRootPath);
    await restoreStashedComponent(isUe4ss: false, gameRootPath: gameRootPath);
    await cleanupRepairBackup(gameRootPath);
  }
}