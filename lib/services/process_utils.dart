import 'dart:async';
import 'dart:io';

import '../constants.dart';

/// Terminates a subprocess with SIGTERM, escalating to SIGKILL if it does not
/// exit within [gracePeriod], and waits briefly for OS handle release.
Future<void> terminateProcessCallbacks({
  required bool Function([ProcessSignal signal]) kill,
  required Future<int> exitCode,
  Duration gracePeriod = AppConstants.processKillGracePeriod,
}) async {
  try {
    kill(ProcessSignal.sigterm);
  } on Object {
    return;
  }
  try {
    await exitCode.timeout(gracePeriod);
    return;
  } on TimeoutException {
    // Escalate to SIGKILL below.
  } on Object {
    return;
  }
  try {
    kill(ProcessSignal.sigkill);
  } on Object {
    return;
  }
  try {
    await exitCode.timeout(gracePeriod);
  } on Object {
    // Best-effort wait; process may already be gone or unkillable.
  }
}

/// Convenience wrapper for terminating a [Process] with escalating signals.
Future<void> terminateProcess(
  Process process, {
  Duration gracePeriod = AppConstants.processKillGracePeriod,
}) => terminateProcessCallbacks(
  kill: process.kill,
  exitCode: process.exitCode,
  gracePeriod: gracePeriod,
);
