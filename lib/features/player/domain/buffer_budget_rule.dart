/// How much an engine may buffer for one open: the port's [BufferBudget],
/// worked out from the [BufferPlan] the player makes for that open.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'network_buffer.dart';

/// Playback starts with this much ahead.
const Duration kStartBuffer = Duration(seconds: 1);

/// Playback goes on after a stall with this much ahead: more than at the
/// start, so that the next stall doesn't follow at once.
const Duration kAfterRebuffer = Duration(seconds: 3);

/// How much of what has played stays, for seeking back.
const Duration kBackBuffer = Duration(seconds: 30);

/// Loading never rests with less than this ahead.
const Duration kMinBuffer = Duration(seconds: 15);

/// How much lies ahead of a film from the web on phones, tablets and Macs:
/// longer than any refusal seen, after which a server lets a film in again. Not
/// more: the engines there fill all they are given, and some servers count what
/// an address fetches in a day.
const Duration kFilmAhead = Duration(seconds: 120);

/// The least that iPhone, iPad and Mac may hold for that: a film's size is read
/// off its label at times, and labels are wrong.
const int kAppleFilmFloorMb = 64;

/// What Android's engine may keep of that film on disk, where most of it lies: an
/// app gets little memory there. It counts what [kFilmAhead] takes by the film's
/// real size, and takes no more than a small part of the storage that is free.
const int kAndroidFilmDiskMb = 1024;

/// The range of the viewer's "buffer length" setting. The ceiling also holds
/// for the length that a picked size gives.
const Duration kBufferLengthFloor = Duration(seconds: 60);
const Duration kBufferLengthCeiling = Duration(seconds: 1800);

/// The most that Windows and Linux hold by themselves, all of it in memory, and
/// what a viewer may pick there on any computer.
const int kDesktopBufferMb = 512;

/// The most an engine may hold of a torrent: TorrServer has the film in memory
/// already, and the engine reads it from there.
const int kTorrentBufferMb = 64;

/// The most an engine may keep on disk, for seeking back without a new request.
/// Nothing on Windows and Linux, where mpv's file only grows.
const int kDiskCacheMb = 256;

/// A size the viewer picked may be up to this many times the device's cap:
/// about a quarter of its RAM. The setting offers up to 1 GB on every device,
/// and on a small one Android kills an app that takes that much.
const int kViewerSizeOverCap = 4;

/// The budget for one open.
///
/// [plan] is [bufferPlanFor]'s answer for this media. [userBufferMb] is the
/// size the viewer picked (`PlayerSettings.bufferOverrideMb`), [userMaxBuffer]
/// the length, and null is Auto for both.
///
/// A film from the web gets [kFilmAhead], but on Windows and Linux. iPhone, iPad
/// and Mac get as many bytes as that and [kBackBuffer] take at its bitrate, where
/// size and length are known. The engine there counts the disk's share as part of
/// what it holds: it gets one only for what the device's cap leaves out. What the
/// viewer picked goes before all of it.
///
/// A [television] gets no disk cache, which would wear out its flash. Pass true
/// also while the form factor isn't known yet.
BufferBudget budgetFromPlan(
  BufferPlan plan, {
  required TargetPlatform platform,
  bool television = false,
  int? userBufferMb,
  Duration? userMaxBuffer,
}) {
  final onDesktop =
      platform == TargetPlatform.windows || platform == TargetPlatform.linux;
  final autoMb = onDesktop
      ? math.min(plan.capMb, kDesktopBufferMb)
      : plan.capMb;
  final mostMb = math.max(
    onDesktop ? kDesktopBufferMb : 0,
    plan.capMb * kViewerSizeOverCap,
  );
  var sizeMb = plan.media == BufferMedia.torrent
      // The size the viewer picked is TorrServer's cache, in bufferPlanFor.
      ? math.min(autoMb, kTorrentBufferMb)
      : math.min(userBufferMb ?? autoMb, mostMb);

  final isFilm = plan.media == BufferMedia.httpFile;
  final isApple =
      platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
  // A television holds as much as its memory does, and the plan says how much.
  final keepsFilm = isFilm && platform == TargetPlatform.android && !television;
  var diskMb = keepsFilm ? kAndroidFilmDiskMb : kDiskCacheMb;
  var seconds = plan.adaptiveSeconds ?? plan.targetSeconds;
  if (keepsFilm) seconds = math.min(seconds, kFilmAhead.inSeconds);
  if (userMaxBuffer != null) {
    seconds = userMaxBuffer.inSeconds.clamp(
      kBufferLengthFloor.inSeconds,
      kBufferLengthCeiling.inSeconds,
    );
  } else if (userBufferMb != null && isFilm) {
    // Without this, a bigger size would change nothing for most films: loading
    // stops at the plan's target, and 180 s at 8 Mbit/s are only 172 MiB. HLS
    // and DASH have the size in the plan's seconds already.
    final held = (sizeMb << 20) * 8 ~/ (plan.bitrateKbps * 1000);
    seconds = math.max(seconds, math.min(held, kBufferLengthCeiling.inSeconds));
  } else if (isFilm && isApple) {
    seconds = math.min(seconds, kFilmAhead.inSeconds);
    final bits = (seconds + kBackBuffer.inSeconds) * plan.bitrateKbps * 1000;
    final wantedMb = math.max(kAppleFilmFloorMb, (bits / 8 / (1 << 20)).ceil());
    if (plan.bitrateFrom == BitrateSource.sizeAndRuntime) {
      sizeMb = math.min(sizeMb, wantedMb);
    }
    diskMb = (wantedMb - sizeMb).clamp(0, kDiskCacheMb);
  }

  final cachesOnDisk =
      switch (platform) {
        TargetPlatform.android ||
        TargetPlatform.iOS ||
        TargetPlatform.macOS => true,
        _ => false,
      } &&
      !television &&
      switch (plan.media) {
        BufferMedia.httpFile || BufferMedia.adaptive => true,
        BufferMedia.live || BufferMedia.torrent || BufferMedia.local => false,
      };

  return BufferBudget(
    // The port refuses a budget without memory.
    maxBytes: math.max(1, sizeMb) << 20,
    minBuffer: kMinBuffer,
    // The port's minBuffer may not be more than its maxBuffer.
    maxBuffer: Duration(seconds: math.max(seconds, kMinBuffer.inSeconds)),
    startBuffer: kStartBuffer,
    afterRebuffer: kAfterRebuffer,
    backBuffer: plan.media == BufferMedia.local ? Duration.zero : kBackBuffer,
    diskCacheBytes: cachesOnDisk ? diskMb << 20 : 0,
  );
}
