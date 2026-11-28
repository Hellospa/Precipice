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
  /// **'Upload any file type here. More than 100MB files are not supported.'**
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
