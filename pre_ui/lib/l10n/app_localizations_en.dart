// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get loginTitle => 'Login Dashboard';

  @override
  String get loginButton => 'Login';

  @override
  String get loginTextNormal => 'Login to access dashboard';

  @override
  String get loginTextError => 'Invalid Administrator password';

  @override
  String get loginTextEmpty => 'Please enter your Administrator password';

  @override
  String get loginTextSuccess => 'Login successful, welcome back!';

  @override
  String get loginTextfieldPlaceholder => 'Enter Administrator password';

  @override
  String get managerGo => 'Go';

  @override
  String get managerSearch => 'Search';

  @override
  String get managerHintDirectoryPath => 'Enter directory path';

  @override
  String get managerHintSearchFile => 'Search file in directory';

  @override
  String get managerToolModeFolder => 'Folder mode';

  @override
  String get managerToolModeSearch => 'Search mode';

  @override
  String get managerToolGo => 'Go to path';

  @override
  String get managerToolSearch => 'Search file';

  @override
  String get managerToolRefresh => 'Refresh';

  @override
  String get managerToolUpload => 'Upload';

  @override
  String get managerToolUndo => 'Undo';

  @override
  String get managerToolRedo => 'Redo';

  @override
  String get managerSplitHint => 'Drag to resize, double-click to reset';

  @override
  String get editorSave => 'Save';

  @override
  String get editorSaved => 'Added to pending changes; click Upload to apply.';

  @override
  String get editorClose => 'Close';

  @override
  String get editorBinaryMessage => 'Binary files cannot be edited';

  @override
  String get editorBinaryHint =>
      'Open it with a suitable tool on your machine.';

  @override
  String get editorTooLargeMessage => 'This file is too large to edit here.';

  @override
  String get editorLoadFailed => 'Failed to load the file.';

  @override
  String get editorRetry => 'Retry';

  @override
  String get editorUnsavedTitle => 'Discard changes?';

  @override
  String get editorUnsavedMessage =>
      'Your changes are not saved and will be lost if you close now.';

  @override
  String get editorDiscard => 'Discard';

  @override
  String get sidebarManager => 'Manager';

  @override
  String get sidebarDashboard => 'Dashboard';

  @override
  String get sidebarSettings => 'Settings';

  @override
  String get dashboardPlaceholder =>
      'Runtime status and statistics will appear here.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsSubtitle =>
      'These preferences stay on this device and are not synced.';

  @override
  String get settingsGeneralSection => 'General';

  @override
  String get settingsEditorSection => 'Editor';

  @override
  String get settingsAccountSection => 'Account';

  @override
  String get settingsDangerSection => 'Danger zone';

  @override
  String get settingsLanguageTitle => 'Language';

  @override
  String settingsLanguageHint(String language) {
    return 'Changes apply immediately. Currently showing: $language.';
  }

  @override
  String get settingsLanguageSystem => 'Follow system';

  @override
  String get settingsEditorFontSizeTitle => 'Font size';

  @override
  String get settingsEditorFontSizeHint =>
      'Only affects the text editor. Default is 12 px.';

  @override
  String get settingsFontSizeDecrease => 'Decrease font size';

  @override
  String get settingsFontSizeIncrease => 'Increase font size';

  @override
  String get settingsEditorLineHeightTitle => 'Line height';

  @override
  String get settingsEditorLineHeightHint =>
      'Vertical spacing between lines. Default is 1.4.';

  @override
  String get settingsEditorPreview => 'Preview';

  @override
  String get settingsLogoutTitle => 'Sign out';

  @override
  String get settingsLogoutHint =>
      'Clears the local token; you will need the admin password again.';

  @override
  String get settingsLogoutConfirmTitle => 'Sign out?';

  @override
  String get settingsLogoutConfirmMessage =>
      'You will need the admin password again. Pending uploads and unsaved edits will be lost.';

  @override
  String get settingsLogoutConfirm => 'Sign out';

  @override
  String get settingsResetTitle => 'Reset all settings';

  @override
  String get settingsResetHint =>
      'Restores language and editor defaults. Files are not affected.';

  @override
  String get settingsResetConfirmTitle => 'Reset all settings?';

  @override
  String get settingsResetConfirmMessage =>
      'Language returns to follow system, and editor size and line height return to defaults. You stay signed in; files and pending changes are untouched.';

  @override
  String get settingsResetConfirm => 'Reset';

  @override
  String get settingsResetDone => 'Settings restored to defaults.';

  @override
  String get settingsAdvancedSection => 'Advanced';

  @override
  String get settingsAdvancedLockedTitle => 'Administrator password required';

  @override
  String get settingsAdvancedLockedHint =>
      'Click to unlock advanced operations';

  @override
  String get settingsAdvancedLockedValue => 'Hidden until verified';

  @override
  String get settingsAdvancedUnlockTitle => 'Verify administrator password';

  @override
  String get settingsAdvancedUnlockMessage =>
      'Advanced operations can change server configuration or scan directories. Re-enter the administrator password to continue.';

  @override
  String get settingsAdvancedPasswordLabel => 'Administrator password';

  @override
  String get settingsAdvancedUnlockAction => 'Unlock';

  @override
  String get settingsAdvancedWrongPassword =>
      'Incorrect administrator password. Try again.';

  @override
  String get settingsAdvancedSessionExpired =>
      'Verification expired. Enter the administrator password again.';

  @override
  String get settingsAdvancedLoading => 'Reading server configuration…';

  @override
  String get settingsAdvancedMinecraftDirTitle => 'Minecraft directory';

  @override
  String get settingsAdvancedMinecraftDirHint =>
      'copyFrom reads files from here.';

  @override
  String get settingsAdvancedEdit => 'Edit';

  @override
  String get settingsAdvancedCoveredDirsTitle => 'Covered directories';

  @override
  String get settingsAdvancedCoveredDirsHint =>
      'The next copyFrom only scans these subdirectories.';

  @override
  String get settingsAdvancedManage => 'Manage';

  @override
  String get settingsAdvancedEmptyDirs => 'No covered directories yet.';

  @override
  String get settingsAdvancedRunCopyFromTitle => 'Rescan and create version';

  @override
  String get settingsAdvancedRunCopyFromHint =>
      'Runs copyFrom with the current configuration. The new version is not set as running automatically.';

  @override
  String get settingsAdvancedRun => 'Run';

  @override
  String get settingsAdvancedRunning => 'Scanning…';

  @override
  String get settingsAdvancedCopyFromConfirmTitle =>
      'Rescan and create version?';

  @override
  String settingsAdvancedCopyFromConfirmMessage(String path) {
    return 'This scans the covered directories under \"$path\" and writes the files into a new version. It may take several minutes. The new version is not set as running automatically.';
  }

  @override
  String settingsAdvancedCopyFromDone(String version) {
    return 'Created version $version. Refresh the version tree in Manager to see it.';
  }

  @override
  String get settingsAdvancedCopyFromUnchanged =>
      'No content changed; no new version was created.';

  @override
  String get settingsAdvancedSessionTitle => 'Advanced access';

  @override
  String get settingsAdvancedSessionHint =>
      'Verified. Locks automatically after 10 minutes.';

  @override
  String get settingsAdvancedLock => 'Lock';

  @override
  String get settingsAdvancedDirsDialogTitle => 'Covered directories';

  @override
  String get settingsAdvancedDirInputHint =>
      'For example config or shaderpacks';

  @override
  String get settingsAdvancedAdd => 'Add';

  @override
  String get settingsAdvancedDone => 'Done';

  @override
  String get settingsAdvancedRemove => 'Remove';

  @override
  String get settingsAdvancedKeepOneDir =>
      'Keep at least one covered directory.';

  @override
  String get settingsAdvancedMinecraftDirDialogTitle =>
      'Edit Minecraft directory';

  @override
  String get settingsAdvancedMinecraftDirInputHint =>
      'Directory path on the server';

  @override
  String get settingsAdvancedSave => 'Save';

  @override
  String get settingsAdvancedDirSaved => 'Minecraft directory updated.';

  @override
  String get settingsAdvancedInvalidInput =>
      'Invalid input: the directory does not exist or the path is not allowed.';

  @override
  String get settingsAdvancedNotFound =>
      'The target does not exist. Refresh and try again.';

  @override
  String get settingsAdvancedNetworkError =>
      'Could not reach the server. Check that it is running.';

  @override
  String get settingsAdvancedFailed => 'The operation failed. Try again later.';

  @override
  String get settingsAdvancedTimeout =>
      'Request timed out. The server may still be working; check the version tree later.';

  @override
  String get versionViewTitle => 'Version View';

  @override
  String get unknownVersion => 'unknown version';

  @override
  String get versionRunning => 'Running';

  @override
  String get versionMenuSetRunning => 'Set as running version';

  @override
  String get versionMenuDelete => 'Delete this version and its descendants';

  @override
  String get versionDeleteTitle => 'Delete version';

  @override
  String versionDeleteMessage(String version, int total) {
    return 'This deletes \"$version\" and every version derived from it ($total in total). This cannot be undone.';
  }

  @override
  String versionDeleteMessageSingle(String version) {
    return 'This deletes version \"$version\". This cannot be undone.';
  }

  @override
  String get versionDeleteRunningWarning =>
      'The running version is inside this range; it will fall back to the nearest surviving version.';

  @override
  String get versionDeleteConfirm => 'Delete';

  @override
  String versionDeleteSuccess(int count) {
    return 'Deleted $count version(s).';
  }

  @override
  String versionSetRunningSuccess(String version) {
    return 'Version \"$version\" is now the running version.';
  }

  @override
  String get syncModeMust => 'Must';

  @override
  String get syncModeOptional => 'Optional';

  @override
  String get syncModeIgnore => 'Ignore';

  @override
  String get syncModeMustTip => 'Client must sync this file';

  @override
  String get syncModeOptionalTip =>
      'Client won\'t sync this file automatically';

  @override
  String get syncModeIgnoreTip => 'Client won\'t sync this file';

  @override
  String get dropOverlayTitle => 'Drag and drop a file here';

  @override
  String get dropOverlayHint =>
      'Upload any file type here. More than 100MB files are not supported.';

  @override
  String get tileMenuOpen => 'Open';

  @override
  String get tileMenuGoUp => 'Go to parent';

  @override
  String get tileMenuSyncMode => 'Sync mode';

  @override
  String get tileMenuActions => 'Actions';

  @override
  String get tileMenuEdit => 'Edit';

  @override
  String get tileMenuCopyPath => 'Copy path';

  @override
  String get tileMenuCopied => 'Path copied to clipboard';

  @override
  String get tileMenuDelete => 'Delete';

  @override
  String get tileMenuDeleteFile => 'Delete file';

  @override
  String get tileMenuDeleteDirectory => 'Delete folder';

  @override
  String tileMenuDeleteFileHint(String name) {
    return 'Delete \"$name\"? It only goes into the pending list; click Upload to apply.';
  }

  @override
  String tileMenuDeleteDirectoryHint(String name) {
    return 'Delete folder \"$name\"? Every file inside it is deleted too. It only goes into the pending list; click Upload to apply.';
  }

  @override
  String errorNetwork(String serverUrl) {
    return 'Could not connect \'$serverUrl\', please check your internet connection or server status.';
  }

  @override
  String errorTimeout(String serverUrl) {
    return 'Request to \'$serverUrl\' timed out, please try again later.';
  }

  @override
  String get errorNotFound => 'Path not found, please check your path.';

  @override
  String get errorServer =>
      'Internal server error. Please try again later or contact the administrator.';

  @override
  String get errorBadRequest =>
      'Bad request, please check your request parameters. You can also contact the devs.';

  @override
  String get errorUnauthorized => 'Unauthorized, please log in again.';

  @override
  String get errorAlreadyAuthenticated =>
      'This session is already authenticated.';

  @override
  String get errorUnknown =>
      'Network error, please try again later or contact the administrator.';

  @override
  String get updateTitle => 'Upload Update';

  @override
  String get updateToBuffer => 'Upload to Buffer';

  @override
  String get updateToBufferTip =>
      'After uploading to the buffer, clients will not sync immediately. Publishing the buffer creates a new version with those changes.';

  @override
  String get updateToBufferSuccess =>
      'Uploaded to the buffer. Publishing it will create a new version for clients to sync.';

  @override
  String get updateToVersion => 'Upload to Version';

  @override
  String get updateToVersionTip =>
      'Uploading creates a new version based on the current one; clients will sync the new version immediately.';

  @override
  String get updateToVersionSuccess =>
      'Created a new version. Clients will sync it immediately.';

  @override
  String get bufferTitle => 'Buffer';

  @override
  String bufferVersion(String version) {
    return 'Version $version';
  }

  @override
  String bufferPendingCount(int count) {
    return '$count pending';
  }

  @override
  String get bufferEmpty => 'No pending changes for this version.';

  @override
  String get bufferPublish => 'Publish';

  @override
  String get bufferDiscard => 'Discard';

  @override
  String get bufferPublishTitle => 'Publish to new version';

  @override
  String bufferPublishMessage(int count, String version) {
    return 'This will create a new version based on $version and write $count changes into it. Clients will sync immediately.';
  }

  @override
  String get bufferDiscardTitle => 'Discard buffered changes';

  @override
  String bufferDiscardMessage(int count) {
    return 'This will discard $count unpublished changes. This cannot be undone.';
  }

  @override
  String bufferPublishSuccess(int count, String version) {
    return 'Published $count changes to new version $version.';
  }

  @override
  String bufferDiscardSuccess(int count) {
    return 'Discarded $count buffered changes.';
  }

  @override
  String get bufferOperationAdd => 'Add';

  @override
  String get bufferOperationModify => 'Modify';

  @override
  String get bufferOperationDelete => 'Delete';

  @override
  String get bufferOperationRename => 'Rename';

  @override
  String get bufferOperationChangeSyncMode => 'Sync mode';
}
