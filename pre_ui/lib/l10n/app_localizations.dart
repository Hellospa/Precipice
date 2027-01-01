import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @loginTitle.
  ///
  /// In en, this message translates to:
  /// **'Login Dashboard'**
  String get loginTitle;

  /// No description provided for @loginButton.
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get loginButton;

  /// No description provided for @loginTextNormal.
  ///
  /// In en, this message translates to:
  /// **'Login to access dashboard'**
  String get loginTextNormal;

  /// No description provided for @loginTextError.
  ///
  /// In en, this message translates to:
  /// **'Invalid Administrator password'**
  String get loginTextError;

  /// No description provided for @loginTextEmpty.
  ///
  /// In en, this message translates to:
  /// **'Please enter your Administrator password'**
  String get loginTextEmpty;

  /// No description provided for @loginTextSuccess.
  ///
  /// In en, this message translates to:
  /// **'Login successful, welcome back!'**
  String get loginTextSuccess;

  /// No description provided for @loginTextfieldPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Enter Administrator password'**
  String get loginTextfieldPlaceholder;

  /// No description provided for @managerGo.
  ///
  /// In en, this message translates to:
  /// **'Go'**
  String get managerGo;

  /// No description provided for @managerSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get managerSearch;

  /// No description provided for @managerHintDirectoryPath.
  ///
  /// In en, this message translates to:
  /// **'Enter directory path'**
  String get managerHintDirectoryPath;

  /// No description provided for @managerHintSearchFile.
  ///
  /// In en, this message translates to:
  /// **'Search file in directory'**
  String get managerHintSearchFile;

  /// No description provided for @managerHintSearchGlobal.
  ///
  /// In en, this message translates to:
  /// **'Search files in all directories'**
  String get managerHintSearchGlobal;

  /// No description provided for @managerHintSearchSubtree.
  ///
  /// In en, this message translates to:
  /// **'Search files in this level and below'**
  String get managerHintSearchSubtree;

  /// No description provided for @managerSearchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching files'**
  String get managerSearchEmpty;

  /// No description provided for @managerSearchScopeGlobal.
  ///
  /// In en, this message translates to:
  /// **'Global'**
  String get managerSearchScopeGlobal;

  /// No description provided for @managerSearchScopeCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get managerSearchScopeCurrent;

  /// No description provided for @managerSearchScopeSubtree.
  ///
  /// In en, this message translates to:
  /// **'Below'**
  String get managerSearchScopeSubtree;

  /// No description provided for @managerSearchScopeGlobalTip.
  ///
  /// In en, this message translates to:
  /// **'Search the whole version tree'**
  String get managerSearchScopeGlobalTip;

  /// No description provided for @managerSearchScopeCurrentTip.
  ///
  /// In en, this message translates to:
  /// **'Only files directly in this level'**
  String get managerSearchScopeCurrentTip;

  /// No description provided for @managerSearchScopeSubtreeTip.
  ///
  /// In en, this message translates to:
  /// **'Search this level and every level below'**
  String get managerSearchScopeSubtreeTip;

  /// No description provided for @managerFileFromPath.
  ///
  /// In en, this message translates to:
  /// **'From {path}'**
  String managerFileFromPath(String path);

  /// No description provided for @managerToolModeFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder mode'**
  String get managerToolModeFolder;

  /// No description provided for @managerToolModeSearch.
  ///
  /// In en, this message translates to:
  /// **'Search mode'**
  String get managerToolModeSearch;

  /// No description provided for @managerToolGo.
  ///
  /// In en, this message translates to:
  /// **'Go to path'**
  String get managerToolGo;

  /// No description provided for @managerToolSearch.
  ///
  /// In en, this message translates to:
  /// **'Search file'**
  String get managerToolSearch;

  /// No description provided for @managerToolRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get managerToolRefresh;

  /// No description provided for @managerToolUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get managerToolUpload;

  /// No description provided for @managerToolUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get managerToolUndo;

  /// No description provided for @managerToolRedo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get managerToolRedo;

  /// No description provided for @managerSplitHint.
  ///
  /// In en, this message translates to:
  /// **'Drag to resize, double-click to reset'**
  String get managerSplitHint;

  /// No description provided for @editorSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get editorSave;

  /// No description provided for @editorSaved.
  ///
  /// In en, this message translates to:
  /// **'Added to pending changes; click Upload to apply.'**
  String get editorSaved;

  /// No description provided for @editorClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get editorClose;

  /// No description provided for @editorBinaryMessage.
  ///
  /// In en, this message translates to:
  /// **'Binary files cannot be edited'**
  String get editorBinaryMessage;

  /// No description provided for @editorBinaryHint.
  ///
  /// In en, this message translates to:
  /// **'Open it with a suitable tool on your machine.'**
  String get editorBinaryHint;

  /// No description provided for @editorTooLargeMessage.
  ///
  /// In en, this message translates to:
  /// **'This file is too large to edit here.'**
  String get editorTooLargeMessage;

  /// No description provided for @editorLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load the file.'**
  String get editorLoadFailed;

  /// No description provided for @editorRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get editorRetry;

  /// No description provided for @editorUnsavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get editorUnsavedTitle;

  /// No description provided for @editorUnsavedMessage.
  ///
  /// In en, this message translates to:
  /// **'Your changes are not saved and will be lost if you close now.'**
  String get editorUnsavedMessage;

  /// No description provided for @editorDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get editorDiscard;

  /// No description provided for @sidebarManager.
  ///
  /// In en, this message translates to:
  /// **'Manager'**
  String get sidebarManager;

  /// No description provided for @sidebarDashboard.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get sidebarDashboard;

  /// No description provided for @sidebarSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get sidebarSettings;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'These preferences stay on this device and are not synced.'**
  String get settingsSubtitle;

  /// No description provided for @settingsGeneralSection.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get settingsGeneralSection;

  /// No description provided for @settingsEditorSection.
  ///
  /// In en, this message translates to:
  /// **'Editor'**
  String get settingsEditorSection;

  /// No description provided for @settingsAccountSection.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get settingsAccountSection;

  /// No description provided for @settingsDangerSection.
  ///
  /// In en, this message translates to:
  /// **'Danger zone'**
  String get settingsDangerSection;

  /// No description provided for @settingsLanguageTitle.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguageTitle;

  /// No description provided for @settingsLanguageHint.
  ///
  /// In en, this message translates to:
  /// **'Changes apply immediately. Currently showing: {language}.'**
  String settingsLanguageHint(String language);

  /// No description provided for @settingsLanguageSystem.
  ///
  /// In en, this message translates to:
  /// **'Follow system'**
  String get settingsLanguageSystem;

  /// No description provided for @settingsEditorFontSizeTitle.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get settingsEditorFontSizeTitle;

  /// No description provided for @settingsEditorFontSizeHint.
  ///
  /// In en, this message translates to:
  /// **'Only affects the text editor. Default is 12 px.'**
  String get settingsEditorFontSizeHint;

  /// No description provided for @settingsFontSizeDecrease.
  ///
  /// In en, this message translates to:
  /// **'Decrease font size'**
  String get settingsFontSizeDecrease;

  /// No description provided for @settingsFontSizeIncrease.
  ///
  /// In en, this message translates to:
  /// **'Increase font size'**
  String get settingsFontSizeIncrease;

  /// No description provided for @settingsEditorLineHeightTitle.
  ///
  /// In en, this message translates to:
  /// **'Line height'**
  String get settingsEditorLineHeightTitle;

  /// No description provided for @settingsEditorLineHeightHint.
  ///
  /// In en, this message translates to:
  /// **'Vertical spacing between lines. Default is 1.4.'**
  String get settingsEditorLineHeightHint;

  /// No description provided for @settingsEditorFontWeightTitle.
  ///
  /// In en, this message translates to:
  /// **'Font weight'**
  String get settingsEditorFontWeightTitle;

  /// No description provided for @settingsEditorFontWeightHint.
  ///
  /// In en, this message translates to:
  /// **'Weight of the editor text. Default is regular.'**
  String get settingsEditorFontWeightHint;

  /// No description provided for @settingsEditorFontWeightRegular.
  ///
  /// In en, this message translates to:
  /// **'Regular'**
  String get settingsEditorFontWeightRegular;

  /// No description provided for @settingsEditorFontWeightBold.
  ///
  /// In en, this message translates to:
  /// **'Bold'**
  String get settingsEditorFontWeightBold;

  /// No description provided for @settingsEditorLineCountTitle.
  ///
  /// In en, this message translates to:
  /// **'Line numbers'**
  String get settingsEditorLineCountTitle;

  /// No description provided for @settingsEditorLineCountHint.
  ///
  /// In en, this message translates to:
  /// **'Show line numbers to the left of the editor.'**
  String get settingsEditorLineCountHint;

  /// No description provided for @settingsEditorPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get settingsEditorPreview;

  /// No description provided for @settingsLogoutTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get settingsLogoutTitle;

  /// No description provided for @settingsLogoutHint.
  ///
  /// In en, this message translates to:
  /// **'Clears the local token; you will need the admin password again.'**
  String get settingsLogoutHint;

  /// No description provided for @settingsLogoutConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign out?'**
  String get settingsLogoutConfirmTitle;

  /// No description provided for @settingsLogoutConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'You will need the admin password again. Pending uploads and unsaved edits will be lost.'**
  String get settingsLogoutConfirmMessage;

  /// No description provided for @settingsLogoutConfirm.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get settingsLogoutConfirm;

  /// No description provided for @settingsResetTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset all settings'**
  String get settingsResetTitle;

  /// No description provided for @settingsResetHint.
  ///
  /// In en, this message translates to:
  /// **'Restores language and editor defaults. Files are not affected.'**
  String get settingsResetHint;

  /// No description provided for @settingsResetConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset all settings?'**
  String get settingsResetConfirmTitle;

  /// No description provided for @settingsResetConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'Language returns to follow system, and editor size, line height, font weight and line numbers return to defaults. You stay signed in; files and pending changes are untouched.'**
  String get settingsResetConfirmMessage;

  /// No description provided for @settingsResetConfirm.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get settingsResetConfirm;

  /// No description provided for @settingsResetDone.
  ///
  /// In en, this message translates to:
  /// **'Settings restored to defaults.'**
  String get settingsResetDone;

  /// No description provided for @settingsAdvancedSection.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get settingsAdvancedSection;

  /// No description provided for @settingsAdvancedLockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Administrator password required'**
  String get settingsAdvancedLockedTitle;

  /// No description provided for @settingsAdvancedLockedHint.
  ///
  /// In en, this message translates to:
  /// **'Click to unlock advanced operations'**
  String get settingsAdvancedLockedHint;

  /// No description provided for @settingsAdvancedLockedValue.
  ///
  /// In en, this message translates to:
  /// **'Hidden until verified'**
  String get settingsAdvancedLockedValue;

  /// No description provided for @settingsAdvancedUnlockTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify administrator password'**
  String get settingsAdvancedUnlockTitle;

  /// No description provided for @settingsAdvancedUnlockMessage.
  ///
  /// In en, this message translates to:
  /// **'Advanced operations can change server configuration or scan directories. Re-enter the administrator password to continue.'**
  String get settingsAdvancedUnlockMessage;

  /// No description provided for @settingsAdvancedPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Administrator password'**
  String get settingsAdvancedPasswordLabel;

  /// No description provided for @settingsAdvancedUnlockAction.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get settingsAdvancedUnlockAction;

  /// No description provided for @settingsAdvancedWrongPassword.
  ///
  /// In en, this message translates to:
  /// **'Incorrect administrator password. Try again.'**
  String get settingsAdvancedWrongPassword;

  /// No description provided for @settingsAdvancedSessionExpired.
  ///
  /// In en, this message translates to:
  /// **'Verification expired. Enter the administrator password again.'**
  String get settingsAdvancedSessionExpired;

  /// No description provided for @settingsAdvancedLoading.
  ///
  /// In en, this message translates to:
  /// **'Reading server configuration…'**
  String get settingsAdvancedLoading;

  /// No description provided for @settingsAdvancedMinecraftDirTitle.
  ///
  /// In en, this message translates to:
  /// **'Minecraft directory'**
  String get settingsAdvancedMinecraftDirTitle;

  /// No description provided for @settingsAdvancedMinecraftDirHint.
  ///
  /// In en, this message translates to:
  /// **'copyFrom reads files from here.'**
  String get settingsAdvancedMinecraftDirHint;

  /// No description provided for @settingsAdvancedEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get settingsAdvancedEdit;

  /// No description provided for @settingsAdvancedCoveredDirsTitle.
  ///
  /// In en, this message translates to:
  /// **'Covered directories'**
  String get settingsAdvancedCoveredDirsTitle;

  /// No description provided for @settingsAdvancedCoveredDirsHint.
  ///
  /// In en, this message translates to:
  /// **'The next copyFrom only scans these subdirectories.'**
  String get settingsAdvancedCoveredDirsHint;

  /// No description provided for @settingsAdvancedManage.
  ///
  /// In en, this message translates to:
  /// **'Manage'**
  String get settingsAdvancedManage;

  /// No description provided for @settingsAdvancedEmptyDirs.
  ///
  /// In en, this message translates to:
  /// **'No covered directories yet.'**
  String get settingsAdvancedEmptyDirs;

  /// No description provided for @settingsAdvancedRunCopyFromTitle.
  ///
  /// In en, this message translates to:
  /// **'Rescan and create version'**
  String get settingsAdvancedRunCopyFromTitle;

  /// No description provided for @settingsAdvancedRunCopyFromHint.
  ///
  /// In en, this message translates to:
  /// **'Runs copyFrom with the current configuration. The new version is not set as running automatically.'**
  String get settingsAdvancedRunCopyFromHint;

  /// No description provided for @settingsAdvancedRun.
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get settingsAdvancedRun;

  /// No description provided for @settingsAdvancedRunning.
  ///
  /// In en, this message translates to:
  /// **'Scanning…'**
  String get settingsAdvancedRunning;

  /// No description provided for @settingsAdvancedCopyFromConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Rescan and create version?'**
  String get settingsAdvancedCopyFromConfirmTitle;

  /// No description provided for @settingsAdvancedCopyFromConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'This scans the covered directories under \"{path}\" and writes the files into a new version. It may take several minutes. The new version is not set as running automatically.'**
  String settingsAdvancedCopyFromConfirmMessage(String path);

  /// No description provided for @settingsAdvancedCopyFromDone.
  ///
  /// In en, this message translates to:
  /// **'Created version {version}. Refresh the version tree in Manager to see it.'**
  String settingsAdvancedCopyFromDone(String version);

  /// No description provided for @settingsAdvancedCopyFromUnchanged.
  ///
  /// In en, this message translates to:
  /// **'No content changed; no new version was created.'**
  String get settingsAdvancedCopyFromUnchanged;

  /// No description provided for @settingsAdvancedSessionTitle.
  ///
  /// In en, this message translates to:
  /// **'Advanced access'**
  String get settingsAdvancedSessionTitle;

  /// No description provided for @settingsAdvancedSessionHint.
  ///
  /// In en, this message translates to:
  /// **'Verified. Locks automatically after 10 minutes.'**
  String get settingsAdvancedSessionHint;

  /// No description provided for @settingsAdvancedLock.
  ///
  /// In en, this message translates to:
  /// **'Lock'**
  String get settingsAdvancedLock;

  /// No description provided for @settingsAdvancedDirsDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Covered directories'**
  String get settingsAdvancedDirsDialogTitle;

  /// No description provided for @settingsAdvancedDirInputHint.
  ///
  /// In en, this message translates to:
  /// **'For example config or shaderpacks'**
  String get settingsAdvancedDirInputHint;

  /// No description provided for @settingsAdvancedAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get settingsAdvancedAdd;

  /// No description provided for @settingsAdvancedDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get settingsAdvancedDone;

  /// No description provided for @settingsAdvancedRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get settingsAdvancedRemove;

  /// No description provided for @settingsAdvancedKeepOneDir.
  ///
  /// In en, this message translates to:
  /// **'Keep at least one covered directory.'**
  String get settingsAdvancedKeepOneDir;

  /// No description provided for @settingsAdvancedMinecraftDirDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit Minecraft directory'**
  String get settingsAdvancedMinecraftDirDialogTitle;

  /// No description provided for @settingsAdvancedMinecraftDirInputHint.
  ///
  /// In en, this message translates to:
  /// **'Directory path on the server'**
  String get settingsAdvancedMinecraftDirInputHint;

  /// No description provided for @settingsAdvancedSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get settingsAdvancedSave;

  /// No description provided for @settingsAdvancedDirSaved.
  ///
  /// In en, this message translates to:
  /// **'Minecraft directory updated.'**
  String get settingsAdvancedDirSaved;

  /// No description provided for @settingsAdvancedInvalidInput.
  ///
  /// In en, this message translates to:
  /// **'Invalid input: the directory does not exist or the path is not allowed.'**
  String get settingsAdvancedInvalidInput;

  /// No description provided for @settingsAdvancedNotFound.
  ///
  /// In en, this message translates to:
  /// **'The target does not exist. Refresh and try again.'**
  String get settingsAdvancedNotFound;

  /// No description provided for @settingsAdvancedNetworkError.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the server. Check that it is running.'**
  String get settingsAdvancedNetworkError;

  /// No description provided for @settingsAdvancedFailed.
  ///
  /// In en, this message translates to:
  /// **'The operation failed. Try again later.'**
  String get settingsAdvancedFailed;

  /// No description provided for @settingsAdvancedTimeout.
  ///
  /// In en, this message translates to:
  /// **'Request timed out. The server may still be working; check the version tree later.'**
  String get settingsAdvancedTimeout;

  /// No description provided for @versionViewTitle.
  ///
  /// In en, this message translates to:
  /// **'Version View'**
  String get versionViewTitle;

  /// No description provided for @unknownVersion.
  ///
  /// In en, this message translates to:
  /// **'unknown version'**
  String get unknownVersion;

  /// No description provided for @versionRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get versionRunning;

  /// No description provided for @versionMenuSetRunning.
  ///
  /// In en, this message translates to:
  /// **'Set as running version'**
  String get versionMenuSetRunning;

  /// No description provided for @versionMenuDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete this version and its descendants'**
  String get versionMenuDelete;

  /// No description provided for @versionMenuRename.
  ///
  /// In en, this message translates to:
  /// **'Rename version'**
  String get versionMenuRename;

  /// No description provided for @versionRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename version'**
  String get versionRenameTitle;

  /// No description provided for @versionRenameLabel.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get versionRenameLabel;

  /// No description provided for @versionRenameConfirm.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get versionRenameConfirm;

  /// No description provided for @versionRenameInvalid.
  ///
  /// In en, this message translates to:
  /// **'The name cannot be empty and must be at most 80 characters.'**
  String get versionRenameInvalid;

  /// No description provided for @versionRenameSuccess.
  ///
  /// In en, this message translates to:
  /// **'Version renamed to \"{name}\".'**
  String versionRenameSuccess(String name);

  /// No description provided for @versionDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete version'**
  String get versionDeleteTitle;

  /// No description provided for @versionDeleteMessage.
  ///
  /// In en, this message translates to:
  /// **'This deletes \"{version}\" and every version derived from it ({total} in total). This cannot be undone.'**
  String versionDeleteMessage(String version, int total);

  /// No description provided for @versionDeleteMessageSingle.
  ///
  /// In en, this message translates to:
  /// **'This deletes version \"{version}\". This cannot be undone.'**
  String versionDeleteMessageSingle(String version);

  /// No description provided for @versionDeleteRunningWarning.
  ///
  /// In en, this message translates to:
  /// **'The running version is inside this range; it will fall back to the nearest surviving version.'**
  String get versionDeleteRunningWarning;

  /// No description provided for @versionDeleteConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get versionDeleteConfirm;

  /// No description provided for @versionDeleteSuccess.
  ///
  /// In en, this message translates to:
  /// **'Deleted {count} version(s).'**
  String versionDeleteSuccess(int count);

  /// No description provided for @versionSetRunningSuccess.
  ///
  /// In en, this message translates to:
  /// **'Version \"{version}\" is now the running version.'**
  String versionSetRunningSuccess(String version);

  /// No description provided for @syncModeMust.
  ///
  /// In en, this message translates to:
  /// **'Must'**
  String get syncModeMust;

  /// No description provided for @syncModeOptional.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get syncModeOptional;

  /// No description provided for @syncModeIgnore.
  ///
  /// In en, this message translates to:
  /// **'Ignore'**
  String get syncModeIgnore;

  /// No description provided for @syncModeMustTip.
  ///
  /// In en, this message translates to:
  /// **'Client must sync this file'**
  String get syncModeMustTip;

  /// No description provided for @syncModeOptionalTip.
  ///
  /// In en, this message translates to:
  /// **'Client won\'t sync this file automatically'**
  String get syncModeOptionalTip;

  /// No description provided for @syncModeIgnoreTip.
  ///
  /// In en, this message translates to:
  /// **'Client won\'t sync this file'**
  String get syncModeIgnoreTip;

  /// No description provided for @dropOverlayTitle.
  ///
  /// In en, this message translates to:
  /// **'Drag and drop a file here'**
  String get dropOverlayTitle;

  /// No description provided for @dropOverlayHint.
  ///
  /// In en, this message translates to:
  /// **'Upload any file type. Large files are uploaded as raw binary streams.'**
  String get dropOverlayHint;

  /// No description provided for @tileMenuOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get tileMenuOpen;

  /// No description provided for @tileMenuGoUp.
  ///
  /// In en, this message translates to:
  /// **'Go to parent'**
  String get tileMenuGoUp;

  /// No description provided for @tileMenuSyncMode.
  ///
  /// In en, this message translates to:
  /// **'Sync mode'**
  String get tileMenuSyncMode;

  /// No description provided for @tileMenuActions.
  ///
  /// In en, this message translates to:
  /// **'Actions'**
  String get tileMenuActions;

  /// No description provided for @tileMenuEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get tileMenuEdit;

  /// No description provided for @tileMenuCopyPath.
  ///
  /// In en, this message translates to:
  /// **'Copy path'**
  String get tileMenuCopyPath;

  /// No description provided for @tileMenuCopied.
  ///
  /// In en, this message translates to:
  /// **'Path copied to clipboard'**
  String get tileMenuCopied;

  /// No description provided for @tileMenuDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get tileMenuDelete;

  /// No description provided for @tileMenuDeleteFile.
  ///
  /// In en, this message translates to:
  /// **'Delete file'**
  String get tileMenuDeleteFile;

  /// No description provided for @tileMenuDeleteDirectory.
  ///
  /// In en, this message translates to:
  /// **'Delete folder'**
  String get tileMenuDeleteDirectory;

  /// No description provided for @tileMenuDeleteFileHint.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"? It only goes into the pending list; click Upload to apply.'**
  String tileMenuDeleteFileHint(String name);

  /// No description provided for @tileMenuDeleteDirectoryHint.
  ///
  /// In en, this message translates to:
  /// **'Delete folder \"{name}\"? Every file inside it is deleted too. It only goes into the pending list; click Upload to apply.'**
  String tileMenuDeleteDirectoryHint(String name);

  /// No description provided for @errorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Could not connect \'{serverUrl}\', please check your internet connection or server status.'**
  String errorNetwork(String serverUrl);

  /// No description provided for @errorTimeout.
  ///
  /// In en, this message translates to:
  /// **'Request to \'{serverUrl}\' timed out, please try again later.'**
  String errorTimeout(String serverUrl);

  /// No description provided for @errorNotFound.
  ///
  /// In en, this message translates to:
  /// **'Path not found, please check your path.'**
  String get errorNotFound;

  /// No description provided for @errorServer.
  ///
  /// In en, this message translates to:
  /// **'Internal server error. Please try again later or contact the administrator.'**
  String get errorServer;

  /// No description provided for @errorBadRequest.
  ///
  /// In en, this message translates to:
  /// **'Bad request, please check your request parameters. You can also contact the devs.'**
  String get errorBadRequest;

  /// No description provided for @errorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Unauthorized, please log in again.'**
  String get errorUnauthorized;

  /// No description provided for @errorAlreadyAuthenticated.
  ///
  /// In en, this message translates to:
  /// **'This session is already authenticated.'**
  String get errorAlreadyAuthenticated;

  /// No description provided for @errorUnknown.
  ///
  /// In en, this message translates to:
  /// **'Network error, please try again later or contact the administrator.'**
  String get errorUnknown;

  /// No description provided for @updateTitle.
  ///
  /// In en, this message translates to:
  /// **'Upload Update'**
  String get updateTitle;

  /// No description provided for @updateToBuffer.
  ///
  /// In en, this message translates to:
  /// **'Upload to Buffer'**
  String get updateToBuffer;

  /// No description provided for @updateToBufferTip.
  ///
  /// In en, this message translates to:
  /// **'After uploading to the buffer, clients will not sync immediately. Publishing the buffer creates a new version with those changes.'**
  String get updateToBufferTip;

  /// No description provided for @updateToBufferSuccess.
  ///
  /// In en, this message translates to:
  /// **'Uploaded to the buffer. Publishing it will create a new version for clients to sync.'**
  String get updateToBufferSuccess;

  /// No description provided for @updateToVersion.
  ///
  /// In en, this message translates to:
  /// **'Upload to Version'**
  String get updateToVersion;

  /// No description provided for @updateToVersionTip.
  ///
  /// In en, this message translates to:
  /// **'Uploading creates a new version based on the current one; clients will sync the new version immediately.'**
  String get updateToVersionTip;

  /// No description provided for @updateToVersionSuccess.
  ///
  /// In en, this message translates to:
  /// **'Created a new version. Clients will sync it immediately.'**
  String get updateToVersionSuccess;

  /// No description provided for @bufferTitle.
  ///
  /// In en, this message translates to:
  /// **'Buffer'**
  String get bufferTitle;

  /// No description provided for @bufferVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String bufferVersion(String version);

  /// No description provided for @bufferPendingCount.
  ///
  /// In en, this message translates to:
  /// **'{count} pending'**
  String bufferPendingCount(int count);

  /// No description provided for @bufferEmpty.
  ///
  /// In en, this message translates to:
  /// **'No pending changes for this version.'**
  String get bufferEmpty;

  /// No description provided for @bufferPublish.
  ///
  /// In en, this message translates to:
  /// **'Publish'**
  String get bufferPublish;

  /// No description provided for @bufferDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get bufferDiscard;

  /// No description provided for @bufferPublishTitle.
  ///
  /// In en, this message translates to:
  /// **'Publish to new version'**
  String get bufferPublishTitle;

  /// No description provided for @bufferPublishMessage.
  ///
  /// In en, this message translates to:
  /// **'This will create a new version based on {version} and write {count} changes into it. Clients will sync immediately.'**
  String bufferPublishMessage(int count, String version);

  /// No description provided for @bufferDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard buffered changes'**
  String get bufferDiscardTitle;

  /// No description provided for @bufferDiscardMessage.
  ///
  /// In en, this message translates to:
  /// **'This will discard {count} unpublished changes. This cannot be undone.'**
  String bufferDiscardMessage(int count);

  /// No description provided for @bufferPublishSuccess.
  ///
  /// In en, this message translates to:
  /// **'Published {count} changes to new version {version}.'**
  String bufferPublishSuccess(int count, String version);

  /// No description provided for @bufferDiscardSuccess.
  ///
  /// In en, this message translates to:
  /// **'Discarded {count} buffered changes.'**
  String bufferDiscardSuccess(int count);

  /// No description provided for @bufferOperationAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get bufferOperationAdd;

  /// No description provided for @bufferOperationModify.
  ///
  /// In en, this message translates to:
  /// **'Modify'**
  String get bufferOperationModify;

  /// No description provided for @bufferOperationDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get bufferOperationDelete;

  /// No description provided for @bufferOperationRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get bufferOperationRename;

  /// No description provided for @bufferOperationChangeSyncMode.
  ///
  /// In en, this message translates to:
  /// **'Sync mode'**
  String get bufferOperationChangeSyncMode;

  /// No description provided for @dashboardSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Server overview'**
  String get dashboardSubtitle;

  /// No description provided for @dashboardAutoRefresh.
  ///
  /// In en, this message translates to:
  /// **'Auto refresh 60s'**
  String get dashboardAutoRefresh;

  /// No description provided for @dashboardRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get dashboardRefresh;

  /// No description provided for @dashboardServiceRunning.
  ///
  /// In en, this message translates to:
  /// **'Service running'**
  String get dashboardServiceRunning;

  /// No description provided for @dashboardServiceError.
  ///
  /// In en, this message translates to:
  /// **'Service unavailable'**
  String get dashboardServiceError;

  /// No description provided for @dashboardCopyAddress.
  ///
  /// In en, this message translates to:
  /// **'Copy address'**
  String get dashboardCopyAddress;

  /// No description provided for @dashboardAddressCopied.
  ///
  /// In en, this message translates to:
  /// **'Address copied'**
  String get dashboardAddressCopied;

  /// No description provided for @dashboardDriftTitle.
  ///
  /// In en, this message translates to:
  /// **'A newer version is not running'**
  String get dashboardDriftTitle;

  /// No description provided for @dashboardViewDiff.
  ///
  /// In en, this message translates to:
  /// **'View diff'**
  String get dashboardViewDiff;

  /// No description provided for @dashboardCurrentVersion.
  ///
  /// In en, this message translates to:
  /// **'Running version'**
  String get dashboardCurrentVersion;

  /// No description provided for @dashboardRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get dashboardRunning;

  /// No description provided for @dashboardPending.
  ///
  /// In en, this message translates to:
  /// **'Unpublished changes'**
  String get dashboardPending;

  /// No description provided for @dashboardNoPending.
  ///
  /// In en, this message translates to:
  /// **'No unpublished changes'**
  String get dashboardNoPending;

  /// No description provided for @dashboardVersionCountLabel.
  ///
  /// In en, this message translates to:
  /// **'Versions'**
  String get dashboardVersionCountLabel;

  /// No description provided for @dashboardNoVersions.
  ///
  /// In en, this message translates to:
  /// **'No versions yet'**
  String get dashboardNoVersions;

  /// No description provided for @dashboardStorage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get dashboardStorage;

  /// No description provided for @dashboardStorageUnknown.
  ///
  /// In en, this message translates to:
  /// **'Waiting for server stats'**
  String get dashboardStorageUnknown;

  /// No description provided for @dashboardTimeline.
  ///
  /// In en, this message translates to:
  /// **'Version timeline'**
  String get dashboardTimeline;

  /// No description provided for @dashboardViewAll.
  ///
  /// In en, this message translates to:
  /// **'View all'**
  String get dashboardViewAll;

  /// No description provided for @dashboardTypeSync.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get dashboardTypeSync;

  /// No description provided for @dashboardTypeWeb.
  ///
  /// In en, this message translates to:
  /// **'Web edit'**
  String get dashboardTypeWeb;

  /// No description provided for @dashboardTypeOther.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get dashboardTypeOther;

  /// No description provided for @dashboardDiffTitle.
  ///
  /// In en, this message translates to:
  /// **'Running vs latest'**
  String get dashboardDiffTitle;

  /// No description provided for @dashboardDiffCompare.
  ///
  /// In en, this message translates to:
  /// **'Compare in Manager'**
  String get dashboardDiffCompare;

  /// No description provided for @dashboardDiffAdd.
  ///
  /// In en, this message translates to:
  /// **'Added'**
  String get dashboardDiffAdd;

  /// No description provided for @dashboardDiffModify.
  ///
  /// In en, this message translates to:
  /// **'Modified'**
  String get dashboardDiffModify;

  /// No description provided for @dashboardDiffDelete.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get dashboardDiffDelete;

  /// No description provided for @dashboardDiffUnchanged.
  ///
  /// In en, this message translates to:
  /// **'Unchanged'**
  String get dashboardDiffUnchanged;

  /// No description provided for @dashboardDiffUpToDate.
  ///
  /// In en, this message translates to:
  /// **'The running version is the latest.'**
  String get dashboardDiffUpToDate;

  /// No description provided for @dashboardDiffUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Diff is unavailable right now.'**
  String get dashboardDiffUnavailable;

  /// No description provided for @dashboardStatus.
  ///
  /// In en, this message translates to:
  /// **'Server status'**
  String get dashboardStatus;

  /// No description provided for @dashboardNormal.
  ///
  /// In en, this message translates to:
  /// **'Healthy'**
  String get dashboardNormal;

  /// No description provided for @dashboardStatusRuntime.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get dashboardStatusRuntime;

  /// No description provided for @dashboardStatusUptime.
  ///
  /// In en, this message translates to:
  /// **'Uptime'**
  String get dashboardStatusUptime;

  /// No description provided for @dashboardStatusAccess.
  ///
  /// In en, this message translates to:
  /// **'Access'**
  String get dashboardStatusAccess;

  /// No description provided for @dashboardStatusIndex.
  ///
  /// In en, this message translates to:
  /// **'Index'**
  String get dashboardStatusIndex;

  /// No description provided for @dashboardStatusPolicy.
  ///
  /// In en, this message translates to:
  /// **'Sync policy'**
  String get dashboardStatusPolicy;

  /// No description provided for @dashboardStatusStarted.
  ///
  /// In en, this message translates to:
  /// **'Started'**
  String get dashboardStatusStarted;

  /// No description provided for @dashboardPendingAction.
  ///
  /// In en, this message translates to:
  /// **'Publish or discard in Manager'**
  String get dashboardPendingAction;

  /// No description provided for @dashboardComposition.
  ///
  /// In en, this message translates to:
  /// **'Content'**
  String get dashboardComposition;

  /// No description provided for @dashboardEmptyBody.
  ///
  /// In en, this message translates to:
  /// **'Run copyFrom in Advanced settings, then publish a version.'**
  String get dashboardEmptyBody;

  /// No description provided for @dashboardOpenManager.
  ///
  /// In en, this message translates to:
  /// **'Open Manager'**
  String get dashboardOpenManager;

  /// No description provided for @dashboardLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to load the dashboard'**
  String get dashboardLoadFailed;

  /// No description provided for @dashboardRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get dashboardRetry;

  /// No description provided for @dashboardJustNow.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get dashboardJustNow;

  /// No description provided for @dashboardRootDir.
  ///
  /// In en, this message translates to:
  /// **'root'**
  String get dashboardRootDir;

  /// No description provided for @dashboardStatsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Statistics unavailable'**
  String get dashboardStatsUnavailable;

  /// No description provided for @dashboardLastUpdated.
  ///
  /// In en, this message translates to:
  /// **'Updated {time}'**
  String dashboardLastUpdated(String time);

  /// No description provided for @dashboardDriftBody.
  ///
  /// In en, this message translates to:
  /// **'{version} has {files} more files than the running version; clients still sync the old content.'**
  String dashboardDriftBody(String version, int files);

  /// No description provided for @dashboardDriftBodyNoCount.
  ///
  /// In en, this message translates to:
  /// **'{version} is newer than the running version; clients still sync the old content.'**
  String dashboardDriftBodyNoCount(String version);

  /// No description provided for @dashboardFiles.
  ///
  /// In en, this message translates to:
  /// **'{count} files'**
  String dashboardFiles(int count);

  /// No description provided for @dashboardPendingCount.
  ///
  /// In en, this message translates to:
  /// **'{count} changes'**
  String dashboardPendingCount(int count);

  /// No description provided for @dashboardPendingDetail.
  ///
  /// In en, this message translates to:
  /// **'{versions} versions · {time}'**
  String dashboardPendingDetail(int versions, String time);

  /// No description provided for @dashboardVersionCount.
  ///
  /// In en, this message translates to:
  /// **'{count}'**
  String dashboardVersionCount(int count);

  /// No description provided for @dashboardLatest.
  ///
  /// In en, this message translates to:
  /// **'Latest {time}'**
  String dashboardLatest(String time);

  /// No description provided for @dashboardStorageDetail.
  ///
  /// In en, this message translates to:
  /// **'{saved}% deduplicated · {blobs} blobs'**
  String dashboardStorageDetail(String saved, int blobs);

  /// No description provided for @dashboardTimelineFooter.
  ///
  /// In en, this message translates to:
  /// **'{count} versions · earliest {earliest}'**
  String dashboardTimelineFooter(int count, String earliest);

  /// No description provided for @dashboardDescSyncedFrom.
  ///
  /// In en, this message translates to:
  /// **'Synced from {name}'**
  String dashboardDescSyncedFrom(String name);

  /// No description provided for @dashboardDescWebUpdate.
  ///
  /// In en, this message translates to:
  /// **'Web edit · {count} changes'**
  String dashboardDescWebUpdate(int count);

  /// No description provided for @dashboardDescPublished.
  ///
  /// In en, this message translates to:
  /// **'Published {count} changes'**
  String dashboardDescPublished(int count);

  /// No description provided for @dashboardDiffNote.
  ///
  /// In en, this message translates to:
  /// **'Latest version has {files} files; counts are relative to the running version.'**
  String dashboardDiffNote(int files);

  /// No description provided for @dashboardIndexDetail.
  ///
  /// In en, this message translates to:
  /// **'{versions} versions · {files} records'**
  String dashboardIndexDetail(int versions, int files);

  /// No description provided for @dashboardPolicyDetail.
  ///
  /// In en, this message translates to:
  /// **'Default {mode} · {rules} rules'**
  String dashboardPolicyDetail(String mode, int rules);

  /// No description provided for @dashboardCompositionLargest.
  ///
  /// In en, this message translates to:
  /// **'Largest file {size}, {percent}% of the version'**
  String dashboardCompositionLargest(String size, String percent);

  /// No description provided for @dashboardCompositionModes.
  ///
  /// In en, this message translates to:
  /// **'All files use {mode} mode'**
  String dashboardCompositionModes(String mode);

  /// No description provided for @dashboardOtherDirs.
  ///
  /// In en, this message translates to:
  /// **'Other {count}'**
  String dashboardOtherDirs(int count);

  /// No description provided for @dashboardMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min ago'**
  String dashboardMinutesAgo(int minutes);

  /// No description provided for @dashboardHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{hours} hr ago'**
  String dashboardHoursAgo(int hours);

  /// No description provided for @dashboardDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{days} days ago'**
  String dashboardDaysAgo(int days);

  /// No description provided for @dashboardUptimeDays.
  ///
  /// In en, this message translates to:
  /// **'{days}d {hours}h'**
  String dashboardUptimeDays(int days, int hours);

  /// No description provided for @dashboardUptimeHours.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m'**
  String dashboardUptimeHours(int hours, int minutes);

  /// No description provided for @dashboardUptimeMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m'**
  String dashboardUptimeMinutes(int minutes);

  /// No description provided for @dashboardPort.
  ///
  /// In en, this message translates to:
  /// **'Port {port}'**
  String dashboardPort(String port);

  /// No description provided for @dashboardNoRunningVersion.
  ///
  /// In en, this message translates to:
  /// **'No running version'**
  String get dashboardNoRunningVersion;

  /// No description provided for @dashboardDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get dashboardDownloads;

  /// No description provided for @dashboardDownloadsIdle.
  ///
  /// In en, this message translates to:
  /// **'Idle'**
  String get dashboardDownloadsIdle;

  /// No description provided for @dashboardNoActiveDownloads.
  ///
  /// In en, this message translates to:
  /// **'No active downloads'**
  String get dashboardNoActiveDownloads;

  /// No description provided for @dashboardDownloadsToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get dashboardDownloadsToday;

  /// No description provided for @dashboardDownloadsWeek.
  ///
  /// In en, this message translates to:
  /// **'Last 7 days'**
  String get dashboardDownloadsWeek;

  /// No description provided for @dashboardDownloadsTotal.
  ///
  /// In en, this message translates to:
  /// **'All time'**
  String get dashboardDownloadsTotal;

  /// No description provided for @dashboardDownloadsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No downloads yet'**
  String get dashboardDownloadsEmpty;

  /// No description provided for @dashboardDownloading.
  ///
  /// In en, this message translates to:
  /// **'{count} downloading'**
  String dashboardDownloading(int count);

  /// No description provided for @dashboardDownloadCount.
  ///
  /// In en, this message translates to:
  /// **'{count} downloads'**
  String dashboardDownloadCount(int count);

  /// No description provided for @dashboardMoreActive.
  ///
  /// In en, this message translates to:
  /// **'+{count} more'**
  String dashboardMoreActive(int count);

  /// No description provided for @dashboardLastDownload.
  ///
  /// In en, this message translates to:
  /// **'Last download {time}'**
  String dashboardLastDownload(String time);

  /// No description provided for @setupTitle.
  ///
  /// In en, this message translates to:
  /// **'First-time setup'**
  String get setupTitle;

  /// No description provided for @setupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'The server generated a default configuration. Finish the steps below to start syncing.'**
  String get setupSubtitle;

  /// No description provided for @setupBootstrapTitle.
  ///
  /// In en, this message translates to:
  /// **'Set the admin password'**
  String get setupBootstrapTitle;

  /// No description provided for @setupBootstrapHint.
  ///
  /// In en, this message translates to:
  /// **'The server has no password yet. Set one with at least 8 characters; you will use it to sign in and to confirm advanced actions.'**
  String get setupBootstrapHint;

  /// No description provided for @setupBootstrapAction.
  ///
  /// In en, this message translates to:
  /// **'Set and continue'**
  String get setupBootstrapAction;

  /// No description provided for @setupUnlockTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter the current admin password'**
  String get setupUnlockTitle;

  /// No description provided for @setupUnlockHint.
  ///
  /// In en, this message translates to:
  /// **'Advanced settings require password verification; it stays valid for 10 minutes.'**
  String get setupUnlockHint;

  /// No description provided for @setupUnlockAction.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get setupUnlockAction;

  /// No description provided for @setupPasswordDefaultWarning.
  ///
  /// In en, this message translates to:
  /// **'This password was generated automatically on first start and has never been changed. It is stored in config.toml, so anyone who can read that file can sign in. Replace it with a password only you know.'**
  String get setupPasswordDefaultWarning;

  /// No description provided for @setupPasswordNew.
  ///
  /// In en, this message translates to:
  /// **'New password (at least 8 characters)'**
  String get setupPasswordNew;

  /// No description provided for @setupPasswordConfirm.
  ///
  /// In en, this message translates to:
  /// **'Repeat the new password'**
  String get setupPasswordConfirm;

  /// No description provided for @setupPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'The passwords do not match.'**
  String get setupPasswordMismatch;

  /// No description provided for @setupDirSection.
  ///
  /// In en, this message translates to:
  /// **'Minecraft directory'**
  String get setupDirSection;

  /// No description provided for @setupDirHint.
  ///
  /// In en, this message translates to:
  /// **'Point at the version folder, e.g. D:\\Pcl\\.minecraft\\versions\\1.20.1-Forge'**
  String get setupDirHint;

  /// No description provided for @setupDirsSection.
  ///
  /// In en, this message translates to:
  /// **'Directories to sync'**
  String get setupDirsSection;

  /// No description provided for @setupDirsHint.
  ///
  /// In en, this message translates to:
  /// **'Checked directories are added to the sync list: “Must” is required for the pack to work, “Optional” is up to you.'**
  String get setupDirsHint;

  /// No description provided for @setupDirsRescan.
  ///
  /// In en, this message translates to:
  /// **'Scan again'**
  String get setupDirsRescan;

  /// No description provided for @setupDirsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No candidate directories found.'**
  String get setupDirsEmpty;

  /// No description provided for @setupDirsCovered.
  ///
  /// In en, this message translates to:
  /// **'Already synced'**
  String get setupDirsCovered;

  /// No description provided for @setupScanSection.
  ///
  /// In en, this message translates to:
  /// **'Create the first version'**
  String get setupScanSection;

  /// No description provided for @setupScanHint.
  ///
  /// In en, this message translates to:
  /// **'Scan the Minecraft directory, store its files on the server and make it the current version.'**
  String get setupScanHint;

  /// No description provided for @setupScanAction.
  ///
  /// In en, this message translates to:
  /// **'Start scanning'**
  String get setupScanAction;

  /// No description provided for @setupScanDone.
  ///
  /// In en, this message translates to:
  /// **'Created version {version} and set it as current.'**
  String setupScanDone(String version);

  /// No description provided for @setupDoneSection.
  ///
  /// In en, this message translates to:
  /// **'Setup complete'**
  String get setupDoneSection;

  /// No description provided for @setupDoneHint.
  ///
  /// In en, this message translates to:
  /// **'First-time setup is done. You can sync files in the manager and adjust sync options in settings.'**
  String get setupDoneHint;

  /// No description provided for @setupStepCounter.
  ///
  /// In en, this message translates to:
  /// **'Step {index} of {total}'**
  String setupStepCounter(int index, int total);

  /// No description provided for @setupContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get setupContinue;

  /// No description provided for @setupSkip.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get setupSkip;

  /// No description provided for @setupFinish.
  ///
  /// In en, this message translates to:
  /// **'Open manager'**
  String get setupFinish;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
