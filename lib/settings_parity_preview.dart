// Isolated visual reference: callbacks do not modify game files.
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import 'settings_page.dart';
import 'l10n/app_localizations.dart';
import 'ui/theme/ios_theme.dart';
import 'ui/theme/app_themes.dart';
import 'ui/theme/app_layout.dart';
import 'ui/widgets/app_title_bar.dart';
void main() async {
 WidgetsFlutterBinding.ensureInitialized();
 await windowManager.ensureInitialized();
 await windowManager.setTitle('Flutter Settings Preview');
 await windowManager.setSize(const Size(1100,700));
 await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
 WindowChrome.merged.value=false;
 runApp(MaterialApp(debugShowCheckedModeBanner:false,theme:IosTheme.dark(),
 locale:const Locale('es'),localizationsDelegates:AppLocalizations.localizationsDelegates,supportedLocales:AppLocalizations.supportedLocales,
 builder:(context,child)=>AppWindowFrame(child:child!),
 home:SettingsPage(
 initialGameRootPath:null,initialApiKey:null,skippedVersions:{},isUe4ssInstalled:false,isCnsCoreInstalled:false,
 onUninstallUE4SS:() async=>false,onUninstallCNS:() async=>false,
 onDeleteAllNexusInfo:(){},onExtractModIds:(){},onTestSelfUpdate:(){},onCheckAppUpdate:() async{},onShowChangelog:() async{},
 onGetSkippedAppVersion:() async=>null,onClearSkippedAppVersion:() async{},isDeveloperModeEnabled:false,
 onSelectGamePath:() async=>null,onShowApiKeyDialog:() async=>null,onManageSkippedVersions:() async{},
 onShowLanguageDialog:(){},onShowAboutDialog:(){},onRefreshMetadata:() async{},onRunSelfHealing:(){},onRepairGameStartup:() async{},
 initialShowModTypeTags:true,onShowModTypeTagsChanged:(_){},initialAutoAssignOutfits:true,onAutoAssignOutfitsChanged:(_){},
 initialThemeId:AppThemeId.dark,onThemeChanged:(_){},initialLayoutId:AppLayoutId.ios,onLayoutChanged:(_){},onRunConflictPatcher:(){},onRevertConflictPatches:(){}
 )));
 await windowManager.show();
}
