import '../world.dart';
import 'bird_mode.dart';
import 'bug_mode.dart';
import 'butterfly_mode.dart';
import 'feather_mode.dart';
import 'fish_mode.dart';
import 'laser_mode.dart';
import 'mouse_mode.dart';
import 'yarn_mode.dart';

GameMode createMode(String id, GameWorld w) => switch (id) {
      'mouse' => MouseMode(w),
      'fish' => FishMode(w),
      'laser' => LaserMode(w),
      'bug' => BugMode(w),
      'butterfly' => ButterflyMode(w),
      'bird' => BirdMode(w),
      'feather' => FeatherMode(w),
      'yarn' => YarnMode(w),
      _ => MouseMode(w),
    };
