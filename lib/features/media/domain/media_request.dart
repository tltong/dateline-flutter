enum MediaKind { photo, video }

enum MediaPurpose { profilePhoto, profileVideo, datePhoto, checkInPhoto }

/// The existing web forms own submission, validation, and storage; only their
/// known media controls may open a native picker.
class MediaRequest {
  const MediaRequest(this.purpose);
  final MediaPurpose purpose;

  MediaKind get kind =>
      purpose == MediaPurpose.profileVideo ? MediaKind.video : MediaKind.photo;

  String get title => switch (purpose) {
    MediaPurpose.profilePhoto => 'Choose a profile photo',
    MediaPurpose.profileVideo => 'Choose a profile video',
    MediaPurpose.datePhoto => 'Choose a date photo',
    MediaPurpose.checkInPhoto => 'Choose a check-in photo',
  };

  static MediaRequest? fromForm({
    required String path,
    required Iterable<String> acceptTypes,
    required bool singleFile,
    required bool capture,
  }) {
    if (!singleFile || capture) return null;
    final types = acceptTypes
        .expand((type) => type.toLowerCase().split(','))
        .map((type) => type.trim())
        .where((type) => type.isNotEmpty)
        .toSet();
    if (types.isEmpty) return null;
    const images = {'image/jpeg', 'image/png', 'image/webp'};
    const videos = {'video/*', '.mov', '.mp4', 'video/mp4', 'video/quicktime'};
    final photo = types.every(images.contains);
    final video = types.every(videos.contains);
    if (path ==
        '/features/accounts/profile_management/pages/profile/profile.html') {
      if (photo) return const MediaRequest(MediaPurpose.profilePhoto);
      if (video) return const MediaRequest(MediaPurpose.profileVideo);
    }
    if (!photo) return null;
    if (path ==
        '/features/safety/share_my_date/pages/dashboard/dashboard.html') {
      return const MediaRequest(MediaPurpose.checkInPhoto);
    }
    if ({
      '/features/dating/date_objects/pages/create-date/create-date.html',
      '/features/dating/date_objects/pages/edit-date/edit-date.html',
      '/features/dating/date_lifecycle/pages/date/date.html',
    }.contains(path)) {
      return const MediaRequest(MediaPurpose.datePhoto);
    }
    return null;
  }
}

enum MediaSource { camera, gallery }
