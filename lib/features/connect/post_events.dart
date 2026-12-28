import 'package:flutter/foundation.dart';

/// In-process signal used to refresh every post surface after a post changes.
class PostEvents {
  PostEvents._();
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);
  static void notifyChanged() => revision.value++;
}
