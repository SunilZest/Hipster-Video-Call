class MeetingResponse {
  final String status;
  final String message;
  final MeetingData data;

  MeetingResponse({
    required this.status,
    required this.message,
    required this.data,
  });

  factory MeetingResponse.fromJson(Map<String, dynamic> json) {
    return MeetingResponse(
      status: json['status'] ?? '',
      message: json['message'] ?? '',
      data: MeetingData.fromJson(json['data'] ?? {}),
    );
  }
}

class MeetingData {
  final MeetingDetails meeting;
  final AttendeeDetails attendee;

  MeetingData({required this.meeting, required this.attendee});

  factory MeetingData.fromJson(Map<String, dynamic> json) {
    return MeetingData(
      meeting: MeetingDetails.fromJson(json['meeting'] ?? {}),
      attendee: AttendeeDetails.fromJson(json['attendee'] ?? {}),
    );
  }
}

class MeetingDetails {
  final String meetingId;
  final String? externalMeetingId;
  final String? mediaRegion;
  final Map<String, dynamic>? mediaPlacement;

  MeetingDetails({
    required this.meetingId,
    this.externalMeetingId,
    this.mediaRegion,
    this.mediaPlacement,
  });

  factory MeetingDetails.fromJson(Map<String, dynamic> json) {
    final mediaPlacement =
        json['MediaPlacement'] ??
        json['mediaPlacement'] ??
        json['media_placement'];

    return MeetingDetails(
      meetingId:
          (json['MeetingId'] ?? json['meeting_id'] ?? json['meetingId'] ?? '')
              .toString(),
      externalMeetingId:
          (json['ExternalMeetingId'] ??
                  json['externalMeetingId'] ??
                  json['external_meeting_id'])
              ?.toString(),
      mediaRegion:
          (json['MediaRegion'] ?? json['mediaRegion'] ?? json['media_region'])
              ?.toString(),
      mediaPlacement: mediaPlacement is Map
          ? Map<String, dynamic>.from(mediaPlacement)
          : null,
    ); 
  }
}

class AttendeeDetails {
  final String externalUserId;
  final String attendeeId;
  final String joinToken;
  final Map<String, dynamic>? capabilities;

  AttendeeDetails({
    required this.externalUserId,
    required this.attendeeId,
    required this.joinToken,
    this.capabilities,
  });

  factory AttendeeDetails.fromJson(Map<String, dynamic> json) {
    return AttendeeDetails(
      externalUserId:
          (json['ExternalUserId'] ??
                  json['externalUserId'] ??
                  json['external_user_id'] ??
                  '')
              .toString(),
      attendeeId:
          (json['AttendeeId'] ??
                  json['attendeeId'] ??
                  json['attendee_id'] ??
                  '')
              .toString(),
      joinToken:
          (json['JoinToken'] ?? json['joinToken'] ?? json['join_token'] ?? '')
              .toString(),
      capabilities: json['Capabilities'] is Map
          ? Map<String, dynamic>.from(json['Capabilities'])
          : json['capabilities'] is Map
          ? Map<String, dynamic>.from(json['capabilities'])
          : null,
    );
  }
}
