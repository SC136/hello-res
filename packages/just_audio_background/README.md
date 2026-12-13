Local Dart source from just_audio_background 0.0.1-beta.17 (MIT, see LICENSE).
The Android Shuffle action replaces Stop and calls the same queue operation as Now Playing.
Hello Res adds a track-specific Android favorite action, callbacks into Music,
and a playback state refresh when the app changes a favorite. Keep these changes
when updating upstream. The compact notification indices cover transport controls only.

Secondary just_audio instances are routed directly to the platform for crossfade. Only the primary player owns the media session.
