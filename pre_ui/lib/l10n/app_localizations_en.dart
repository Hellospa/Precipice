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
  String get managerHintSearchGlobal => 'Search files in all directories';

  @override
  String get managerHintSearchSubtree => 'Search files in this level and below';

  @override
  String get managerSearchEmpty => 'No matching files';

  @override
  String get managerSearchScopeGlobal => 'Global';

  @override
  String get managerSearchScopeCurrent => 'Current';

  @override
  String get managerSearchScopeSubtree => 'Below';

  @override
  String get managerSearchScopeGlobalTip => 'Search the whole version tree';

  @override
  String get managerSearchScopeCurrentTip =>
      'Only files directly in this level';

  @override
  String get managerSearchScopeSubtreeTip =>
      'Search this level and every level below';

  @override
  String managerFileFromPath(String path) {
    return 'From $path';
  }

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
  String get settingsEditorFontWeightTitle => 'Font weight';

  @override
  String get settingsEditorFontWeightHint =>
      'Weight of the editor text. Default is regular.';

  @override
  String get settingsEditorFontWeightRegular => 'Regular';

  @override
  String get settingsEditorFontWeightBold => 'Bold';

  @override
  String get settingsEditorLineCountTitle => 'Line numbers';

  @override
  String get settingsEditorLineCountHint =>
      'Show line numbers to the left of the editor.';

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
      'Language returns to follow system, and editor size, line height, font weight and line numbers return to defaults. You stay signed in; files and pending changes are untouched.';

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
  String get versionMenuRename => 'Rename version';

  @override
  String get versionRenameTitle => 'Rename version';

  @override
  String get versionRenameLabel => 'Display name';

  @override
  String get versionRenameConfirm => 'Rename';

  @override
  String get versionRenameInvalid =>
      'The name cannot be empty and must be at most 80 characters.';

  @override
  String versionRenameSuccess(String name) {
    return 'Version renamed to \"$name\".';
  }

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
      'Upload any file type. Large files are uploaded as raw binary streams.';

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

  @override
  String get dashboardSubtitle => 'Server overview';

  @override
  String get dashboardAutoRefresh => 'Auto refresh 60s';

  @override
  String get dashboardRefresh => 'Refresh';

  @override
  String get dashboardServiceRunning => 'Service running';

  @override
  String get dashboardServiceError => 'Service unavailable';

  @override
  String get dashboardCopyAddress => 'Copy address';

  @override
  String get dashboardAddressCopied => 'Address copied';

  @override
  String get dashboardDriftTitle => 'A newer version is not running';

  @override
  String get dashboardViewDiff => 'View diff';

  @override
  String get dashboardCurrentVersion => 'Running version';

  @override
  String get dashboardRunning => 'Running';

  @override
  String get dashboardPending => 'Unpublished changes';

  @override
  String get dashboardNoPending => 'No unpublished changes';

  @override
  String get dashboardVersionCountLabel => 'Versions';

  @override
  String get dashboardNoVersions => 'No versions yet';

  @override
  String get dashboardStorage => 'Storage';

  @override
  String get dashboardStorageUnknown => 'Waiting for server stats';

  @override
  String get dashboardTimeline => 'Version timeline';

  @override
  String get dashboardViewAll => 'View all';

  @override
  String get dashboardTypeSync => 'Sync';

  @override
  String get dashboardTypeWeb => 'Web edit';

  @override
  String get dashboardTypeOther => 'Version';

  @override
  String get dashboardDiffTitle => 'Running vs latest';

  @override
  String get dashboardDiffCompare => 'Compare in Manager';

  @override
  String get dashboardDiffAdd => 'Added';

  @override
  String get dashboardDiffModify => 'Modified';

  @override
  String get dashboardDiffDelete => 'Deleted';

  @override
  String get dashboardDiffUnchanged => 'Unchanged';

  @override
  String get dashboardDiffUpToDate => 'The running version is the latest.';

  @override
  String get dashboardDiffUnavailable => 'Diff is unavailable right now.';

  @override
  String get dashboardStatus => 'Server status';

  @override
  String get dashboardNormal => 'Healthy';

  @override
  String get dashboardStatusRuntime => 'Status';

  @override
  String get dashboardStatusUptime => 'Uptime';

  @override
  String get dashboardStatusAccess => 'Access';

  @override
  String get dashboardStatusIndex => 'Index';

  @override
  String get dashboardStatusPolicy => 'Sync policy';

  @override
  String get dashboardStatusStarted => 'Started';

  @override
  String get dashboardPendingAction => 'Publish or discard in Manager';

  @override
  String get dashboardComposition => 'Content';

  @override
  String get dashboardEmptyBody =>
      'Run copyFrom in Advanced settings, then publish a version.';

  @override
  String get dashboardOpenManager => 'Open Manager';

  @override
  String get dashboardLoadFailed => 'Failed to load the dashboard';

  @override
  String get dashboardRetry => 'Retry';

  @override
  String get dashboardJustNow => 'just now';

  @override
  String get dashboardRootDir => 'root';

  @override
  String get dashboardStatsUnavailable => 'Statistics unavailable';

  @override
  String dashboardLastUpdated(String time) {
    return 'Updated $time';
  }

  @override
  String dashboardDriftBody(String version, int files) {
    final intl.NumberFormat filesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String filesString = filesNumberFormat.format(files);

    return '$version has $filesString more files than the running version; clients still sync the old content.';
  }

  @override
  String dashboardDriftBodyNoCount(String version) {
    return '$version is newer than the running version; clients still sync the old content.';
  }

  @override
  String dashboardFiles(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString files';
  }

  @override
  String dashboardPendingCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString changes';
  }

  @override
  String dashboardPendingDetail(int versions, String time) {
    final intl.NumberFormat versionsNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String versionsString = versionsNumberFormat.format(versions);

    return '$versionsString versions · $time';
  }

  @override
  String dashboardVersionCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString';
  }

  @override
  String dashboardLatest(String time) {
    return 'Latest $time';
  }

  @override
  String dashboardStorageDetail(String saved, int blobs) {
    final intl.NumberFormat blobsNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String blobsString = blobsNumberFormat.format(blobs);

    return '$saved% deduplicated · $blobsString blobs';
  }

  @override
  String dashboardTimelineFooter(int count, String earliest) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString versions · earliest $earliest';
  }

  @override
  String dashboardDescSyncedFrom(String name) {
    return 'Synced from $name';
  }

  @override
  String dashboardDescWebUpdate(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Web edit · $countString changes';
  }

  @override
  String dashboardDescPublished(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Published $countString changes';
  }

  @override
  String dashboardDiffNote(int files) {
    final intl.NumberFormat filesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String filesString = filesNumberFormat.format(files);

    return 'Latest version has $filesString files; counts are relative to the running version.';
  }

  @override
  String dashboardIndexDetail(int versions, int files) {
    final intl.NumberFormat versionsNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String versionsString = versionsNumberFormat.format(versions);
    final intl.NumberFormat filesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String filesString = filesNumberFormat.format(files);

    return '$versionsString versions · $filesString records';
  }

  @override
  String dashboardPolicyDetail(String mode, int rules) {
    final intl.NumberFormat rulesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String rulesString = rulesNumberFormat.format(rules);

    return 'Default $mode · $rulesString rules';
  }

  @override
  String dashboardCompositionLargest(String size, String percent) {
    return 'Largest file $size, $percent% of the version';
  }

  @override
  String dashboardCompositionModes(String mode) {
    return 'All files use $mode mode';
  }

  @override
  String dashboardOtherDirs(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return 'Other $countString';
  }

  @override
  String dashboardMinutesAgo(int minutes) {
    final intl.NumberFormat minutesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String minutesString = minutesNumberFormat.format(minutes);

    return '$minutesString min ago';
  }

  @override
  String dashboardHoursAgo(int hours) {
    final intl.NumberFormat hoursNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String hoursString = hoursNumberFormat.format(hours);

    return '$hoursString hr ago';
  }

  @override
  String dashboardDaysAgo(int days) {
    final intl.NumberFormat daysNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String daysString = daysNumberFormat.format(days);

    return '$daysString days ago';
  }

  @override
  String dashboardUptimeDays(int days, int hours) {
    final intl.NumberFormat daysNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String daysString = daysNumberFormat.format(days);
    final intl.NumberFormat hoursNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String hoursString = hoursNumberFormat.format(hours);

    return '${daysString}d ${hoursString}h';
  }

  @override
  String dashboardUptimeHours(int hours, int minutes) {
    final intl.NumberFormat hoursNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String hoursString = hoursNumberFormat.format(hours);
    final intl.NumberFormat minutesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String minutesString = minutesNumberFormat.format(minutes);

    return '${hoursString}h ${minutesString}m';
  }

  @override
  String dashboardUptimeMinutes(int minutes) {
    final intl.NumberFormat minutesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String minutesString = minutesNumberFormat.format(minutes);

    return '${minutesString}m';
  }

  @override
  String dashboardPort(String port) {
    return 'Port $port';
  }

  @override
  String get dashboardNoRunningVersion => 'No running version';

  @override
  String get dashboardDownloads => 'Downloads';

  @override
  String get dashboardDownloadsIdle => 'Idle';

  @override
  String get dashboardNoActiveDownloads => 'No active downloads';

  @override
  String get dashboardDownloadsToday => 'Today';

  @override
  String get dashboardDownloadsWeek => 'Last 7 days';

  @override
  String get dashboardDownloadsTotal => 'All time';

  @override
  String get dashboardDownloadsEmpty => 'No downloads yet';

  @override
  String dashboardDownloading(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString downloading';
  }

  @override
  String dashboardDownloadCount(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '$countString downloads';
  }

  @override
  String dashboardMoreActive(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '+$countString more';
  }

  @override
  String dashboardLastDownload(String time) {
    return 'Last download $time';
  }

  @override
  String get setupTitle => 'First-time setup';

  @override
  String get setupSubtitle =>
      'The server generated a default configuration. Finish the steps below to start syncing.';

  @override
  String get setupBootstrapTitle => 'Set the admin password';

  @override
  String get setupBootstrapHint =>
      'The server has no password yet. Set one with at least 8 characters; you will use it to sign in and to confirm advanced actions.';

  @override
  String get setupBootstrapAction => 'Set and continue';

  @override
  String get setupUnlockTitle => 'Enter the current admin password';

  @override
  String get setupUnlockHint =>
      'Advanced settings require password verification; it stays valid for 10 minutes.';

  @override
  String get setupUnlockAction => 'Verify';

  @override
  String get setupPasswordDefaultWarning =>
      'This password was generated automatically on first start and has never been changed. It is stored in config.toml, so anyone who can read that file can sign in. Replace it with a password only you know.';

  @override
  String get setupPasswordNew => 'New password (at least 8 characters)';

  @override
  String get setupPasswordConfirm => 'Repeat the new password';

  @override
  String get setupPasswordMismatch => 'The passwords do not match.';

  @override
  String get setupDirSection => 'Minecraft directory';

  @override
  String get setupDirHint =>
      'Point at the version folder, e.g. D:\\Pcl\\.minecraft\\versions\\1.20.1-Forge';

  @override
  String get setupDirsSection => 'Directories to sync';

  @override
  String get setupDirsHint =>
      'Checked directories are added to the sync list: “Must” is required for the pack to work, “Optional” is up to you.';

  @override
  String get setupDirsRescan => 'Scan again';

  @override
  String get setupDirsEmpty => 'No candidate directories found.';

  @override
  String get setupDirsCovered => 'Already synced';

  @override
  String get setupScanSection => 'Create the first version';

  @override
  String get setupScanHint =>
      'Scan the Minecraft directory, store its files on the server and make it the current version.';

  @override
  String get setupScanAction => 'Start scanning';

  @override
  String setupScanDone(String version) {
    return 'Created version $version and set it as current.';
  }

  @override
  String get setupDoneSection => 'Setup complete';

  @override
  String get setupDoneHint =>
      'First-time setup is done. You can sync files in the manager and adjust sync options in settings.';

  @override
  String setupStepCounter(int index, int total) {
    return 'Step $index of $total';
  }

  @override
  String get setupContinue => 'Continue';

  @override
  String get setupSkip => 'Later';

  @override
  String get setupFinish => 'Open manager';
}
