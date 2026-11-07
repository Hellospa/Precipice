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
  String get versionViewTitle => 'Version View';

  @override
  String get unknownVersion => 'unknown version';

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
      'After uploading to the buffer, the client will not sync the files immediately. The buffered content must be published to a version for it to take effect.';

  @override
  String get updateToBufferSuccess =>
      'Uploaded to the buffer. Clients will sync it after it is published to a version.';

  @override
  String get updateToVersion => 'Upload to Version';

  @override
  String get updateToVersionTip =>
      'After uploading to a version, the client will sync the files immediately. A version will be generated upon publishing.';

  @override
  String get updateToVersionSuccess =>
      'Uploaded to the version. Clients will sync the files immediately.';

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
  String get bufferPublishTitle => 'Publish to version';

  @override
  String bufferPublishMessage(int count, String version) {
    return 'This will write $count changes into version $version. Clients will sync immediately.';
  }

  @override
  String get bufferDiscardTitle => 'Discard buffered changes';

  @override
  String bufferDiscardMessage(int count) {
    return 'This will discard $count unpublished changes. This cannot be undone.';
  }

  @override
  String bufferPublishSuccess(int count, String version) {
    return 'Published $count changes to version $version.';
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
