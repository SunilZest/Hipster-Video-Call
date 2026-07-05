import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/meeting_model.dart';
import 'package:flutter/material.dart';

class MeetingRepository {
  final String baseUrl = "https://assess.hipster-dev.com/api";
  final String apiKey = "qxsm2peuW5ZiMz5Nq7DS";

  Future<MeetingResponse> requestMeeting({
    required String type,
    String? meetingId,
    Map<String, dynamic>? injectedPlacement,
    String? injectedRegion,
    String? injectedExternalMeetingId,
  }) async {
    final response = await _post(type: type, meetingId: meetingId);

    debugPrint("------------------------------------------------------------");
    debugPrint("REQUEST  type=$type meetingId=$meetingId");
    debugPrint("Status:  ${response.statusCode}");
    debugPrint("Body:    ${response.body}");
    debugPrint("------------------------------------------------------------");

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception('Server error: ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    if (decoded['status'] != 'success') {
      throw Exception(decoded['message'] ?? 'Meeting request failed');
    }

    final meetingResp = MeetingResponse.fromJson(decoded);

    if (type == 'client' && meetingId != null) {
      Map<String, dynamic>? placementToUse = meetingResp.data.meeting.mediaPlacement;

      if (placementToUse == null || placementToUse.isEmpty) {
        if (injectedPlacement != null) {
          debugPrint("Using injected MediaPlacement from Room ID");
          placementToUse = injectedPlacement;
        } else {
          debugPrint("MediaPlacement missing — fetching full meeting details…");
          try {
            final fullDetails = await _fetchFullMeetingDetails(meetingId);
            placementToUse = fullDetails.mediaPlacement;
          } catch (e) {
            debugPrint("Failed to fetch full details: $e");
          }
        }
      }

      // Use injected region/externalMeetingId if available (backend may return wrong ones)
      final finalRegion = injectedRegion ?? meetingResp.data.meeting.mediaRegion;
      final finalExternalId = injectedExternalMeetingId ?? meetingResp.data.meeting.externalMeetingId;

      debugPrint("Final mediaRegion: $finalRegion");
      debugPrint("Final externalMeetingId: $finalExternalId");
      debugPrint("Final placement keys: ${placementToUse?.keys.toList()}");

      return MeetingResponse(
        status: meetingResp.status,
        message: meetingResp.message,
        data: MeetingData(
          meeting: MeetingDetails(
            meetingId: meetingResp.data.meeting.meetingId,
            externalMeetingId: finalExternalId,
            mediaRegion: finalRegion,
            mediaPlacement: placementToUse,
          ),
          attendee: meetingResp.data.attendee,
        ),
      );
    }

    return meetingResp;
  }

  Future<MeetingDetails> _fetchFullMeetingDetails(String meetingId) async {
    final response = await _post(type: 'agent', meetingId: meetingId);

    debugPrint("Full details response: ${response.statusCode}");
    debugPrint("Body: ${response.body}");

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
        'Failed to fetch meeting details: ${response.statusCode}',
      );
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    if (decoded['status'] != 'success') {
      throw Exception(decoded['message'] ?? 'Failed to fetch meeting details');
    }

    final data = decoded['data'] as Map<String, dynamic>? ?? {};
    return MeetingDetails.fromJson(
      data['meeting'] as Map<String, dynamic>? ?? {},
    );
  }

  Future<http.Response> _post({required String type, String? meetingId}) {
    final params = <String, String>{'type': type};
    if (meetingId != null) params['meeting_id'] = meetingId;

    final uri = Uri.parse('$baseUrl/meetings').replace(queryParameters: params);

    return http.post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        'x-api-key': apiKey,
        'Accept': 'application/json',
      },
      body: '{}',
    );
  }
}
