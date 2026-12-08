// lib/l10n/cns_native_strings.dart
//
// Textos de la instalación del CNS nuevo (nativo, sobre DNA). Van aquí (y no en
// los .arb) para que compile sin regenerar las localizaciones, igual que
// nexus_oauth_strings.dart. Idiomas: en, es; el resto usa inglés.
import 'package:flutter/widgets.dart';

class CnsNativeStrings {
  final String migrateTitle;
  final String migrateBody; // usa {version}
  final String migrateKeeps;
  final String migrateUe4ssRemoved;
  final String migrateUe4ssKept;
  final String migrateBackup;
  final String migrateAction;
  final String migratedTitle;
  final String installedTip;
  final String ue4ssRemovedNote;
  final String ue4ssKeptNote;
  final String backupNote; // usa {path}
  final String looseDefaultsNote; // usa {count}
  final String gameRunningTitle;
  final String gameRunningMessage;
  final String filesLockedMessage;
  final String legacyPackageTitle;
  final String legacyPackageMessage;
  final String unknownVersionNote;
  final String versionLabel; // usa {version}
  final String checkUpdateTitle;
  final String checking;
  final String upToDate;
  final String checkFailed;
  final String needsApiKey;
  final String tapToDownload;
  final String uninstallRemoved; // usa {count}
  final String uninstallRestored; // usa {count}
  final String uninstallKeptShared;
  final String uninstallUserData;
  final String uninstallUnavailable;

  const CnsNativeStrings({
    required this.migrateTitle,
    required this.migrateBody,
    required this.migrateKeeps,
    required this.migrateUe4ssRemoved,
    required this.migrateUe4ssKept,
    required this.migrateBackup,
    required this.migrateAction,
    required this.migratedTitle,
    required this.installedTip,
    required this.ue4ssRemovedNote,
    required this.ue4ssKeptNote,
    required this.backupNote,
    required this.looseDefaultsNote,
    required this.gameRunningTitle,
    required this.gameRunningMessage,
    required this.filesLockedMessage,
    required this.legacyPackageTitle,
    required this.legacyPackageMessage,
    required this.unknownVersionNote,
    required this.versionLabel,
    required this.checkUpdateTitle,
    required this.checking,
    required this.upToDate,
    required this.checkFailed,
    required this.needsApiKey,
    required this.tapToDownload,
    required this.uninstallRemoved,
    required this.uninstallRestored,
    required this.uninstallKeptShared,
    required this.uninstallUserData,
    required this.uninstallUnavailable,
  });

  static const CnsNativeStrings en = CnsNativeStrings(
    migrateTitle: 'Upgrade to the new Custom Nanosuit System',
    migrateBody:
        'The old CNS (UE4SS version) was found. It will be replaced by version {version}, which runs on DNA and no longer needs UE4SS.',
    migrateKeeps:
        'Your outfit mods, outfit configs and saved presets are kept.',
    migrateUe4ssRemoved:
        'UE4SS is not needed anymore and no other mod uses it, so it will be removed too.',
    migrateUe4ssKept:
        'UE4SS stays installed because other mods still use it; only the old CNS is switched off.',
    migrateBackup:
        'Everything that is removed is first saved to a backup folder, and put back automatically if the installation fails.',
    migrateAction: 'Upgrade',
    migratedTitle: 'Custom Nanosuit System upgraded',
    installedTip:
        'Start the game, load into the world and press N for the CNS menu (F2 opens the mod menu).',
    ue4ssRemovedNote: 'UE4SS was removed (it was not needed).',
    ue4ssKeptNote: 'UE4SS was kept for your other mods; the old CNS is disabled in it.',
    backupNote: 'Backup of the old files: {path}',
    looseDefaultsNote:
        '{count} old default outfit file(s) were moved to the backup (the new ones live in Cosmetics/).',
    gameRunningTitle: 'Close the game first',
    gameRunningMessage:
        'Stellar Blade is running and its files are in use. Close the game and try again. Nothing was changed.',
    filesLockedMessage:
        'Some game files are in use (is Stellar Blade or its launcher still open?) or your antivirus blocked them. Nothing was left half-installed: the previous files were put back.',
    legacyPackageTitle: 'This is the old CNS',
    legacyPackageMessage:
        'You already have the new CNS installed (it runs on DNA). This package is the old UE4SS version and would break it, so it was not installed.',
    unknownVersionNote: 'The version of this package could not be detected.',
    versionLabel: 'Version {version}',
    checkUpdateTitle: 'Check for CNS updates',
    checking: 'Checking…',
    upToDate: 'Custom Nanosuit System is up to date.',
    checkFailed: 'Could not check for updates. Try again later.',
    needsApiKey: 'A Nexus Mods API key (or sign-in) is needed to check for updates.',
    tapToDownload: 'Tap to download',
    uninstallRemoved: '{count} file(s) installed by CNS were removed.',
    uninstallRestored: '{count} original file(s) it had replaced were put back.',
    uninstallKeptShared:
        'DNA (the loader and its core) was kept because other DNA mods use it.',
    uninstallUserData:
        'Your presets, settings and outfit mods were not touched.',
    uninstallUnavailable:
        'Uninstall unavailable: this CNS version has no matching uninstall method (it was not installed by the app, or it changed afterwards). Install it again from the app to enable it.',
  );

  static const CnsNativeStrings es = CnsNativeStrings(
    migrateTitle: 'Actualizar al nuevo Custom Nanosuit System',
    migrateBody:
        'Se encontró el CNS antiguo (versión UE4SS). Se reemplazará por la versión {version}, que funciona sobre DNA y ya no necesita UE4SS.',
    migrateKeeps:
        'Se conservan tus mods de outfits, las configuraciones de outfits y tus presets guardados.',
    migrateUe4ssRemoved:
        'UE4SS ya no hace falta y ningún otro mod lo usa, así que también se quitará.',
    migrateUe4ssKept:
        'UE4SS se queda instalado porque otros mods lo siguen usando; solo se desactiva el CNS antiguo.',
    migrateBackup:
        'Todo lo que se quita se guarda antes en una carpeta de respaldo y se devuelve solo si la instalación falla.',
    migrateAction: 'Actualizar',
    migratedTitle: 'Custom Nanosuit System actualizado',
    installedTip:
        'Inicia el juego, entra al mundo y pulsa N para el menú de CNS (F2 abre el menú de mods).',
    ue4ssRemovedNote: 'Se quitó UE4SS (ya no hacía falta).',
    ue4ssKeptNote: 'Se conservó UE4SS para tus otros mods; el CNS antiguo quedó desactivado en él.',
    backupNote: 'Respaldo de los archivos antiguos: {path}',
    looseDefaultsNote:
        'Se movieron {count} archivo(s) de outfits por defecto antiguos al respaldo (los nuevos están en Cosmetics/).',
    gameRunningTitle: 'Cierra el juego primero',
    gameRunningMessage:
        'Stellar Blade está abierto y sus archivos están en uso. Ciérralo e inténtalo de nuevo. No se cambió nada.',
    filesLockedMessage:
        'Algunos archivos del juego están en uso (¿sigue abierto Stellar Blade o su launcher?) o tu antivirus los bloqueó. No quedó nada a medias: se devolvieron los archivos anteriores.',
    legacyPackageTitle: 'Este es el CNS antiguo',
    legacyPackageMessage:
        'Ya tienes instalado el CNS nuevo (funciona sobre DNA). Este paquete es la versión antigua con UE4SS y lo rompería, por eso no se instaló.',
    unknownVersionNote: 'No se pudo detectar la versión de este paquete.',
    versionLabel: 'Versión {version}',
    checkUpdateTitle: 'Buscar actualizaciones de CNS',
    checking: 'Comprobando…',
    upToDate: 'Custom Nanosuit System está actualizado.',
    checkFailed: 'No se pudo comprobar las actualizaciones. Inténtalo más tarde.',
    needsApiKey: 'Se necesita una API key de Nexus Mods (o iniciar sesión) para buscar actualizaciones.',
    tapToDownload: 'Toca para descargar',
    uninstallRemoved: 'Se quitaron {count} archivo(s) que instaló CNS.',
    uninstallRestored: 'Se devolvieron {count} archivo(s) originales que había reemplazado.',
    uninstallKeptShared:
        'Se conservó DNA (el loader y su núcleo) porque otros mods de DNA lo usan.',
    uninstallUserData:
        'No se tocaron tus presets, ajustes ni mods de outfits.',
    uninstallUnavailable:
        'Desinstalar no disponible: esta versión de CNS no tiene un método de desinstalación que le corresponda (no la instaló la app, o cambió después). Instálala de nuevo desde la app para activarlo.',
  );

  static CnsNativeStrings of(BuildContext context) {
    switch (Localizations.localeOf(context).languageCode) {
      case 'es':
        return es;
      default:
        return en;
    }
  }
}
