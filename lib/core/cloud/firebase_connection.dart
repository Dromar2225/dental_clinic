import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';

enum CloudConnectionState {
  reachable,
  accessUnavailable,
  offline,
  notConfigured,
  failed,
}

class CloudConnectionResult {
  const CloudConnectionResult(this.state, {this.projectId});
  final CloudConnectionState state;
  final String? projectId;
}

/// Checks the configured Firebase project without sending patient records.
Future<CloudConnectionResult> checkFirebaseConnection() async {
  if (Firebase.apps.isEmpty) {
    return const CloudConnectionResult(CloudConnectionState.notConfigured);
  }
  final projectId = Firebase.app().options.projectId;
  try {
    await FirebaseFirestore.instance
        .doc('app_status/connection')
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 12));
    return CloudConnectionResult(
      CloudConnectionState.reachable,
      projectId: projectId,
    );
  } on FirebaseException catch (error) {
    final state = switch (error.code) {
      'permission-denied' ||
      'unauthenticated' => CloudConnectionState.accessUnavailable,
      'unavailable' || 'deadline-exceeded' => CloudConnectionState.offline,
      _ => CloudConnectionState.failed,
    };
    return CloudConnectionResult(state, projectId: projectId);
  } on TimeoutException {
    return CloudConnectionResult(
      CloudConnectionState.offline,
      projectId: projectId,
    );
  } catch (_) {
    return CloudConnectionResult(
      CloudConnectionState.failed,
      projectId: projectId,
    );
  }
}
