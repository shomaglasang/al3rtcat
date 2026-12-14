import 'dart:convert';
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

const navy = Color(0xff102a43);
const blue = Color(0xff2878c8);
const ink = Color(0xff172b4d);
const muted = Color(0xff64748b);

Color alertIndicatorColor(String color) {
  switch (color.toLowerCase()) {
    case 'green':
      return const Color(0xff2e8b57);
    case 'red':
      return const Color(0xffc0392b);
    case 'yellow':
      return const Color(0xffd4a017);
    case 'orange':
      return const Color(0xffd97706);
    case 'blue':
      return const Color(0xff2878c8);
    case 'grey':
      return const Color(0xff64748b);
    case 'black':
      return const Color(0xff1f2937);
    case 'white':
      return const Color(0xff94a3b8);
    default:
      return muted;
  }
}

class WarningTrianglePainter extends CustomPainter {
  const WarningTrianglePainter({required this.background});

  final Color background;

  @override
  void paint(Canvas canvas, Size size) {
    final triangle = Path()
      ..moveTo(size.width / 2, 1)
      ..lineTo(size.width - 1, size.height - 1)
      ..lineTo(1, size.height - 1)
      ..close();
    canvas.drawPath(triangle, Paint()..color = background);

    final markColor = background.computeLuminance() > .55
        ? Colors.black87
        : Colors.white;
    final mark = Paint()
      ..color = markColor
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final centerX = size.width / 2;
    canvas.drawLine(
      Offset(centerX, size.height * .38),
      Offset(centerX, size.height * .67),
      mark,
    );
    canvas.drawCircle(
      Offset(centerX, size.height * .82),
      1.2,
      Paint()..color = markColor,
    );
  }

  @override
  bool shouldRepaint(covariant WarningTrianglePainter oldDelegate) =>
      oldDelegate.background != background;
}

class HistoryPoint {
  const HistoryPoint({required this.time, required this.value});

  final DateTime time;
  final double value;
}

class HistoryGraphPainter extends CustomPainter {
  const HistoryGraphPainter(this.points);

  final List<HistoryPoint> points;

  void drawLabel(
    Canvas canvas,
    String text,
    Offset offset, {
    double width = 48,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(fontSize: 9, color: muted),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: width);
    painter.paint(canvas, offset);
  }

  String formatValue(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value.toStringAsFixed(2);
  }

  String formatTime(DateTime time, bool includeDate) {
    final local = time.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    if (!includeDate) return '$hour:$minute';
    return '${local.month}/${local.day} $hour:$minute';
  }

  @override
  void paint(Canvas canvas, Size size) {
    const leftMargin = 48.0;
    const bottomMargin = 30.0;
    final chart = Rect.fromLTWH(
      leftMargin,
      8,
      max(1, size.width - leftMargin - 8),
      max(1, size.height - bottomMargin - 8),
    );
    final axis = Paint()
      ..color = const Color(0xffcbd5e1)
      ..strokeWidth = 1;
    final grid = Paint()
      ..color = const Color(0xffe5edf5)
      ..strokeWidth = 1;
    final line = Paint()
      ..color = blue
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(chart.bottomLeft, chart.bottomRight, axis);
    canvas.drawLine(chart.topLeft, chart.bottomLeft, axis);
    if (points.isEmpty) return;
    final values = points.map((point) => point.value).toList();
    final minimum = values.reduce(min);
    final maximum = values.reduce(max);
    final range = maximum - minimum == 0 ? 1.0 : maximum - minimum;
    for (var tick = 0; tick <= 4; tick++) {
      final fraction = tick / 4;
      final y = chart.bottom - fraction * chart.height;
      canvas.drawLine(Offset(chart.left, y), Offset(chart.right, y), grid);
      drawLabel(
        canvas,
        formatValue(minimum + range * fraction),
        Offset(0, y - 6),
      );
    }
    final includeDate =
        points.last.time.difference(points.first.time).inHours > 48;
    final xIndexes =
        points.length == 1
              ? [0]
              : <int>{0, points.length ~/ 2, points.length - 1}.toList()
          ..sort();
    for (final index in xIndexes) {
      final x = points.length == 1
          ? chart.center.dx
          : chart.left + chart.width * index / (points.length - 1);
      final label = formatTime(points[index].time, includeDate);
      final labelWidth = index == xIndexes.last ? 78.0 : 64.0;
      final labelX = index == 0
          ? x
          : index == xIndexes.last
          ? x - labelWidth
          : x - labelWidth / 2;
      drawLabel(
        canvas,
        label,
        Offset(labelX, chart.bottom + 8),
        width: labelWidth,
      );
    }
    final path = Path();
    for (var index = 0; index < points.length; index++) {
      final x = points.length == 1
          ? chart.center.dx
          : chart.left + chart.width * index / (points.length - 1);
      final y =
          chart.bottom -
          ((points[index].value - minimum) / range * chart.height);
      if (index == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant HistoryGraphPainter oldDelegate) =>
      oldDelegate.points != points;
}

void main() => runApp(const AlertCatApp());

enum AppPage {
  home,
  help,
  login,
  register,
  forgotPassword,
  resetPassword,
  dashboard,
  devices,
  alerts,
  account,
  users,
  systems,
  groups,
  locations,
  networks,
  profiles,
  monitors,
  datapoints,
  panels,
  indicators,
  notes,
  contacts,
  contactGroups,
  periods,
  notificationProfiles,
  operators,
  publicDashboard,
}

enum Role { administrator, networkAdmin, operator }

extension RoleLabel on Role {
  String get label => name == 'networkAdmin'
      ? 'Network Admin'
      : name[0].toUpperCase() + name.substring(1);
}

class User {
  User({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.created,
    this.status = 'active',
    this.address = '',
    this.city = '',
    this.country = '',
    this.mobileNumber = '',
    this.operatorAccess = 'read_only',
  });
  final int id;
  String name;
  final String email;
  Role role;
  final DateTime created;
  String status;
  final String address;
  final String city;
  final String country;
  final String mobileNumber;
  String operatorAccess;

  factory User.fromJson(Map<String, dynamic> json) => User(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: (json['fullname'] ?? json['name'] ?? '').toString(),
    email: json['email'].toString(),
    role: Role.values.firstWhere(
      (role) =>
          role.name == json['user_type'] ||
          role.name == json['role'] ||
          (role == Role.networkAdmin && json['user_type'] == 'network_admin'),
      orElse: () => Role.networkAdmin,
    ),
    created:
        DateTime.tryParse(json['created_at']?.toString() ?? '') ??
        DateTime.now(),
    status: (json['status'] ?? 'pending').toString(),
    address: (json['address'] ?? '').toString(),
    city: (json['city'] ?? '').toString(),
    country: (json['country'] ?? '').toString(),
    mobileNumber: (json['mobile_number'] ?? '').toString(),
    operatorAccess: (json['operator_access'] ?? 'read_only').toString(),
  );
}

class OperatorItem {
  OperatorItem({
    required this.id,
    required this.name,
    required this.email,
    required this.joined,
    required this.lastLogin,
    required this.status,
    required this.access,
  });
  final int id;
  final String name, email, joined, lastLogin, status;
  String access;
  factory OperatorItem.fromJson(Map<String, dynamic> json) => OperatorItem(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: '${json['fullname'] ?? ''}',
    email: '${json['email'] ?? ''}',
    joined: '${json['created_at'] ?? ''}',
    lastLogin: '${json['last_login'] ?? ''}',
    status: '${json['status'] ?? 'active'}',
    access: '${json['operator_access'] ?? 'read_only'}',
  );
}

class OperatorInvitation {
  OperatorInvitation({
    required this.id,
    required this.email,
    required this.invitedAt,
    required this.url,
  });
  final int id;
  final String email, invitedAt, url;
  factory OperatorInvitation.fromJson(Map<String, dynamic> json) =>
      OperatorInvitation(
        id: (json['id'] as num?)?.toInt() ?? 0,
        email: '${json['email'] ?? ''}',
        invitedAt: '${json['created_at'] ?? ''}',
        url: '${json['invitation_url'] ?? ''}',
      );
}

class PublicDashboardSearchResult {
  const PublicDashboardSearchResult({required this.name, required this.slug});
  final String name;
  final String slug;

  factory PublicDashboardSearchResult.fromJson(Map<String, dynamic> json) =>
      PublicDashboardSearchResult(
        name: (json['name'] ?? '').toString(),
        slug: (json['slug'] ?? '').toString(),
      );
}

class DirectoryItem {
  DirectoryItem({
    required this.id,
    required this.name,
    this.description = '',
    this.ownerId = 0,
    this.count = 0,
  });
  final int id;
  String name;
  String description;
  final int ownerId;
  int count;
  factory DirectoryItem.fromJson(Map<String, dynamic> json) {
    final rawCount =
        json['device_count'] ??
        json['device_group_count'] ??
        json['device_location_count'];
    final count = rawCount is num
        ? rawCount.toInt()
        : int.tryParse('$rawCount') ?? 0;
    return DirectoryItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      ownerId: (json['owner_id'] as num?)?.toInt() ?? 0,
      name: (json['name'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      count: count,
    );
  }
}

class DirectoryRelationItem {
  DirectoryRelationItem({
    required this.id,
    required this.name,
    this.description = '',
    this.membershipId = 0,
  });
  final int id;
  final String name;
  final String description;
  final int membershipId;
  factory DirectoryRelationItem.fromJson(Map<String, dynamic> json) =>
      DirectoryRelationItem(
        id: (json['id'] as num?)?.toInt() ?? 0,
        name: (json['name'] ?? '').toString(),
        description: (json['description'] ?? '').toString(),
        membershipId: (json['membership_id'] as num?)?.toInt() ?? 0,
      );
}

class ContactItem {
  ContactItem({
    required this.id,
    required this.shortname,
    required this.fullname,
    required this.email,
    required this.mobile,
    required this.whatsapp,
    required this.status,
    this.membershipId,
  });
  final int id;
  String shortname, fullname, email, mobile, whatsapp, status;
  final int? membershipId;
  factory ContactItem.fromJson(Map<String, dynamic> json) => ContactItem(
    id: (json['id'] as num?)?.toInt() ?? 0,
    shortname: '${json['shortname'] ?? ''}',
    fullname: '${json['fullname'] ?? ''}',
    email: '${json['email_address'] ?? ''}',
    mobile: '${json['mobile_number'] ?? ''}',
    whatsapp: '${json['whatsapp_number'] ?? ''}',
    status: '${json['status'] ?? 'active'}',
    membershipId: (json['membership_id'] as num?)?.toInt(),
  );
}

class ContactGroupItem {
  ContactGroupItem({
    required this.id,
    required this.name,
    required this.description,
    required this.status,
    required this.contacts,
    this.contactCount = 0,
  });
  final int id;
  String name, description, status;
  final int contactCount;
  List<ContactItem> contacts;
  factory ContactGroupItem.fromJson(Map<String, dynamic> json) =>
      ContactGroupItem(
        id: (json['id'] as num?)?.toInt() ?? 0,
        name: '${json['group_name'] ?? ''}',
        description: '${json['description'] ?? ''}',
        status: '${json['status'] ?? 'active'}',
        contactCount:
            (json['contact_count'] as num?)?.toInt() ??
            ((json['contacts'] as List?)?.length ?? 0),
        contacts: ((json['contacts'] as List?) ?? [])
            .map((item) => ContactItem.fromJson(item as Map<String, dynamic>))
            .toList(),
      );
}

class PeriodDayTimeItem {
  PeriodDayTimeItem({
    required this.id,
    required this.periodId,
    required this.day,
    required this.startTime,
    required this.endTime,
  });
  final int id;
  final int periodId;
  String day, startTime, endTime;
  factory PeriodDayTimeItem.fromJson(Map<String, dynamic> json) =>
      PeriodDayTimeItem(
        id: (json['id'] as num?)?.toInt() ?? 0,
        periodId: (json['period_id'] as num?)?.toInt() ?? 0,
        day: '${json['day'] ?? 'Sunday'}',
        startTime: '${json['start_time'] ?? '00:00'}',
        endTime: '${json['end_time'] ?? '01:00'}',
      );
}

class PeriodItem {
  PeriodItem({
    required this.id,
    required this.name,
    required this.description,
    required this.status,
    required this.dayTimes,
  });
  final int id;
  String name, description, status;
  List<PeriodDayTimeItem> dayTimes;
  factory PeriodItem.fromJson(Map<String, dynamic> json) => PeriodItem(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: '${json['name'] ?? ''}',
    description: '${json['description'] ?? ''}',
    status: '${json['status'] ?? 'active'}',
    dayTimes: ((json['day_times'] as List?) ?? [])
        .map((item) => PeriodDayTimeItem.fromJson(item as Map<String, dynamic>))
        .toList(),
  );
}

class NotificationProfileItem {
  NotificationProfileItem({
    required this.id,
    required this.name,
    required this.description,
    required this.periodId,
    required this.periodName,
    required this.status,
    required this.contactGroups,
    required this.notifyOnIndicatorChanges,
    required this.notifyWhenOffline,
    required this.notifyWhenOnline,
    required this.notifyFlagColors,
    required this.notifyDotColors,
    required this.notifyIcons,
    required this.maxNotifications,
    required this.notificationInterval,
  });
  final int id;
  String name, description, periodName, status;
  int? periodId;
  List<DirectoryItem> contactGroups;
  bool notifyOnIndicatorChanges, notifyWhenOffline, notifyWhenOnline;
  List<String> notifyFlagColors, notifyDotColors, notifyIcons;
  int maxNotifications, notificationInterval;
  factory NotificationProfileItem.fromJson(Map<String, dynamic> json) =>
      NotificationProfileItem(
        id: (json['id'] as num?)?.toInt() ?? 0,
        name: '${json['name'] ?? ''}',
        description: '${json['description'] ?? ''}',
        periodId: (json['period_id'] as num?)?.toInt(),
        periodName: '${json['period_name'] ?? ''}',
        status: '${json['status'] ?? 'active'}',
        contactGroups: ((json['contact_groups'] as List?) ?? [])
            .map(
              (item) => DirectoryItem(
                id: (item['id'] as num?)?.toInt() ?? 0,
                name: '${item['group_name'] ?? ''}',
                description: '${item['description'] ?? ''}',
              ),
            )
            .toList(),
        notifyOnIndicatorChanges:
            json['notify_on_indicator_changes'] == true ||
            json['notify_on_indicator_changes'] == 1 ||
            '${json['notify_on_indicator_changes']}' == '1',
        notifyWhenOffline:
            json['notify_when_offline'] == true ||
            json['notify_when_offline'] == 1 ||
            '${json['notify_when_offline']}' == '1',
        notifyWhenOnline:
            json['notify_when_online'] == true ||
            json['notify_when_online'] == 1 ||
            '${json['notify_when_online']}' == '1',
        notifyFlagColors: ((json['notify_flag_colors'] as List?) ?? [])
            .map((value) => '$value')
            .toList(),
        notifyDotColors: ((json['notify_dot_colors'] as List?) ?? [])
            .map((value) => '$value')
            .toList(),
        notifyIcons: ((json['notify_icons'] as List?) ?? [])
            .map((value) => '$value')
            .toList(),
        maxNotifications: (json['max_notifications'] as num?)?.toInt() ?? 1,
        notificationInterval:
            (json['notification_interval'] as num?)?.toInt() ?? 30,
      );
}

class AlertItem {
  AlertItem({
    required this.id,
    required this.dateTime,
    required this.deviceName,
    required this.deviceStatus,
    required this.datapointName,
    required this.value,
    required this.eventName,
    required this.rangeName,
    required this.flagColor,
    required this.dotColor,
    required this.contactGroups,
  });
  final int id;
  final String dateTime,
      deviceName,
      deviceStatus,
      datapointName,
      value,
      eventName,
      rangeName,
      flagColor,
      dotColor,
      contactGroups;
  factory AlertItem.fromJson(Map<String, dynamic> json) => AlertItem(
    id: (json['id'] as num?)?.toInt() ?? 0,
    dateTime: '${json['triggered_at'] ?? ''}',
    deviceName: '${json['device_name'] ?? ''}',
    deviceStatus: '${json['device_operational_status'] ?? 'Unknown'}',
    datapointName: '${json['datapoint_name'] ?? ''}',
    value: '${json['datapoint_value'] ?? ''}',
    eventName: '${json['event_name'] ?? ''}',
    rangeName: '${json['indicator_range_name'] ?? ''}',
    flagColor: '${json['indicator_flag_color'] ?? ''}',
    dotColor: '${json['indicator_dot_color'] ?? ''}',
    contactGroups: '${json['contact_group_names'] ?? ''}',
  );
}

class AlertPageData {
  AlertPageData({
    required this.items,
    required this.total,
    required this.page,
    required this.perPage,
    required this.totalPages,
  });
  final List<AlertItem> items;
  final int total, page, perPage, totalPages;
  factory AlertPageData.fromJson(Map<String, dynamic> json) => AlertPageData(
    items: ((json['items'] as List?) ?? [])
        .map((item) => AlertItem.fromJson(item as Map<String, dynamic>))
        .toList(),
    total: (json['total'] as num?)?.toInt() ?? 0,
    page: (json['page'] as num?)?.toInt() ?? 1,
    perPage: (json['per_page'] as num?)?.toInt() ?? 25,
    totalPages: (json['total_pages'] as num?)?.toInt() ?? 1,
  );
}

class DeviceItem {
  DeviceItem({
    required this.id,
    required this.name,
    required this.type,
    required this.status,
    required this.operationalStatus,
    this.description = '',
    this.macAddress = '',
    this.devEui = '',
    this.devAddr = '',
    this.deviceProfileId,
    this.lastSeen = '',
    this.hasTelemetry = false,
    this.enableManualTelemetry = false,
    this.ownerId = 0,
  });
  final int id;
  final int ownerId;
  String name;
  String type;
  String description;
  String status;
  String operationalStatus;
  String macAddress;
  String devEui;
  String devAddr;
  int? deviceProfileId;
  String lastSeen;
  bool hasTelemetry;
  bool enableManualTelemetry;
  factory DeviceItem.fromJson(Map<String, dynamic> json) => DeviceItem(
    id: (json['id'] as num?)?.toInt() ?? 0,
    ownerId: (json['owner_id'] as num?)?.toInt() ?? 0,
    name: (json['name'] ?? '').toString(),
    type: (json['type'] ?? 'Sensor').toString(),
    description: (json['description'] ?? '').toString(),
    status: (json['status'] ?? 'Active').toString(),
    operationalStatus: (json['operational_status'] ?? 'Unknown').toString(),
    macAddress: (json['mac_address'] ?? '').toString(),
    devEui: (json['dev_eui'] ?? '').toString(),
    devAddr: (json['dev_addr'] ?? '').toString(),
    deviceProfileId: (json['device_profile_id'] as num?)?.toInt(),
    lastSeen: (json['last_seen_at'] ?? '').toString(),
    hasTelemetry:
        json['has_telemetry'] == true ||
        json['has_telemetry'] == 1 ||
        '${json['has_telemetry']}' == '1',
    enableManualTelemetry:
        json['enable_manual_telemetry'] == true ||
        json['enable_manual_telemetry'] == 1 ||
        '${json['enable_manual_telemetry']}' == '1',
  );
}

class DeviceProfileItem {
  DeviceProfileItem({
    required this.id,
    required this.name,
    required this.description,
    required this.telemetryRetentionPeriod,
    required this.operationalStatusChangeMaxTime,
    this.ownerId = 0,
  });
  final int id;
  final int ownerId;
  String name;
  String description;
  int telemetryRetentionPeriod;
  int operationalStatusChangeMaxTime;

  factory DeviceProfileItem.fromJson(Map<String, dynamic> json) =>
      DeviceProfileItem(
        id: (json['id'] as num?)?.toInt() ?? 0,
        ownerId: (json['owner_id'] as num?)?.toInt() ?? 0,
        name: (json['name'] ?? '').toString(),
        description: (json['description'] ?? '').toString(),
        telemetryRetentionPeriod:
            (json['telemetry_retention_period'] as num?)?.toInt() ?? 7,
        operationalStatusChangeMaxTime:
            (json['operational_status_change_max_time'] as num?)?.toInt() ?? 30,
      );
}

class DatapointItem {
  DatapointItem({
    required this.id,
    required this.deviceId,
    required this.deviceName,
    required this.name,
    required this.description,
    required this.telemetryKey,
    required this.unit,
    required this.indicatorProfileId,
    required this.notificationProfileId,
    required this.status,
    required this.enableIndicator,
    required this.enableAlert,
    required this.showNotificationIcon,
    required this.enableGraphHistory,
    this.currentValue = '',
  });
  final int id;
  final int deviceId;
  final String deviceName;
  String name;
  String description;
  String telemetryKey;
  String unit;
  int? indicatorProfileId;
  int? notificationProfileId;
  String status;
  bool enableIndicator;
  bool enableAlert;
  bool showNotificationIcon;
  bool enableGraphHistory;
  String currentValue;

  factory DatapointItem.fromJson(Map<String, dynamic> json) => DatapointItem(
    id: (json['id'] as num?)?.toInt() ?? 0,
    deviceId: (json['device_id'] as num?)?.toInt() ?? 0,
    deviceName: (json['device_name'] ?? '').toString(),
    name: (json['name'] ?? '').toString(),
    description: (json['description'] ?? '').toString(),
    telemetryKey: (json['telemetry_key'] ?? '').toString(),
    unit: (json['unit'] ?? '').toString(),
    indicatorProfileId: (json['indicator_id'] as num?)?.toInt(),
    notificationProfileId: (json['notification_profile_id'] as num?)?.toInt(),
    status: (json['status'] ?? 'active').toString(),
    enableIndicator:
        json['enable_indicator'] == true ||
        json['enable_indicator'] == 1 ||
        json['enable_indicator'] == '1',
    enableAlert:
        json['enable_alert'] == true ||
        json['enable_alert'] == 1 ||
        json['enable_alert'] == '1',
    showNotificationIcon:
        json['show_notification_icon'] == true ||
        json['show_notification_icon'] == 1 ||
        json['show_notification_icon'] == '1',
    enableGraphHistory:
        json['enable_graph_history'] == true ||
        json['enable_graph_history'] == 1 ||
        json['enable_graph_history'] == '1',
    currentValue: (json['current_value'] ?? '').toString(),
  );
}

class PanelItem {
  PanelItem({
    required this.id,
    required this.name,
    required this.description,
    required this.status,
    required this.maxRows,
    required this.maxColumns,
    required this.showStatistics,
    this.ownerId = 0,
  });
  final int id;
  final int ownerId;
  String name;
  String description;
  String status;
  int maxRows;
  int maxColumns;
  bool showStatistics;

  factory PanelItem.fromJson(Map<String, dynamic> json) => PanelItem(
    id: (json['id'] as num?)?.toInt() ?? 0,
    ownerId: (json['owner_id'] as num?)?.toInt() ?? 0,
    name: (json['name'] ?? '').toString(),
    description: (json['description'] ?? '').toString(),
    status: (json['status'] ?? 'Active').toString(),
    maxRows: (json['max_rows'] as num?)?.toInt() ?? 1,
    maxColumns: (json['max_columns'] as num?)?.toInt() ?? 1,
    showStatistics:
        json['show_statistics'] == true ||
        json['show_statistics'] == 1 ||
        json['show_statistics'] == '1',
  );
}

class NoteItem {
  NoteItem({
    required this.id,
    required this.name,
    required this.text,
    required this.backgroundColor,
    required this.colspan,
    required this.rowspan,
    this.ownerId = 0,
  });
  final int id;
  final int ownerId;
  String name;
  String text;
  String backgroundColor;
  int colspan;
  int rowspan;

  factory NoteItem.fromJson(Map<String, dynamic> json) => NoteItem(
    id: (json['id'] as num?)?.toInt() ?? 0,
    ownerId: (json['owner_id'] as num?)?.toInt() ?? 0,
    name: (json['name'] ?? '').toString(),
    text: (json['note_text'] ?? '').toString(),
    backgroundColor: (json['background_color'] ?? '').toString(),
    colspan: (json['colspan'] as num?)?.toInt() ?? 0,
    rowspan: (json['rowspan'] as num?)?.toInt() ?? 0,
  );
}

class IndicatorRangeItem {
  IndicatorRangeItem({
    required this.id,
    required this.indicatorId,
    required this.name,
    required this.type,
    required this.highValue,
    required this.lowValue,
    required this.flagColor,
    required this.dotColor,
    required this.icon,
  });
  final int id;
  final int indicatorId;
  String name;
  String type;
  String highValue;
  String lowValue;
  String flagColor;
  String dotColor;
  String icon;

  factory IndicatorRangeItem.fromJson(Map<String, dynamic> json) =>
      IndicatorRangeItem(
        id: (json['id'] as num?)?.toInt() ?? 0,
        indicatorId: (json['indicator_id'] as num?)?.toInt() ?? 0,
        name: (json['name'] ?? '').toString(),
        type: (json['type'] ?? 'Numeric').toString(),
        highValue: (json['high_value'] ?? '').toString(),
        lowValue: (json['low_value'] ?? '').toString(),
        flagColor: (json['flag_color'] ?? '').toString(),
        dotColor: (json['dot_color'] ?? '').toString(),
        icon: (json['icon'] ?? '').toString(),
      );
}

class IndicatorItem {
  IndicatorItem({
    required this.id,
    required this.name,
    required this.description,
    required this.ranges,
    this.ownerId = 0,
  });
  final int id;
  final int ownerId;
  String name;
  String description;
  List<IndicatorRangeItem> ranges;

  factory IndicatorItem.fromJson(Map<String, dynamic> json) => IndicatorItem(
    id: (json['id'] as num?)?.toInt() ?? 0,
    ownerId: (json['owner_id'] as num?)?.toInt() ?? 0,
    name: (json['name'] ?? '').toString(),
    description: (json['description'] ?? '').toString(),
    ranges: ((json['ranges'] as List?) ?? [])
        .map(
          (item) => IndicatorRangeItem.fromJson(item as Map<String, dynamic>),
        )
        .toList(),
  );
}

class PanelDatapointItem {
  PanelDatapointItem({
    required this.id,
    required this.panelId,
    required this.row,
    required this.column,
    required this.datapointId,
    required this.datapointName,
    required this.unit,
    required this.displayName,
    required this.currentValue,
    required this.telemetryTimestamp,
    required this.deviceOperationalStatus,
    required this.indicatorFlagColor,
    required this.indicatorDotColor,
    required this.indicatorIcon,
    required this.indicatorRangeName,
    required this.lastIndicatorRangeName,
    required this.notificationCount,
    required this.showNotificationIcon,
    required this.enableGraphHistory,
    required this.showValue,
    required this.showIndicators,
    this.noteId,
    this.noteText = '',
    this.noteBackgroundColor = '',
    this.colspan = 1,
    this.rowspan = 1,
    this.elementType = 'Datapoint',
  });
  final int id;
  final int panelId;
  final int row;
  final int column;
  final int datapointId;
  final String datapointName;
  final String unit;
  String displayName;
  final String currentValue;
  final String telemetryTimestamp;
  final String deviceOperationalStatus;
  final String indicatorFlagColor;
  final String indicatorDotColor;
  final String indicatorIcon;
  final String indicatorRangeName;
  final String lastIndicatorRangeName;
  final int notificationCount;
  final bool showNotificationIcon;
  final bool enableGraphHistory;
  bool showValue;
  bool showIndicators;
  final int? noteId;
  final String noteText;
  final String noteBackgroundColor;
  final int colspan;
  final int rowspan;
  final String elementType;

  factory PanelDatapointItem.fromJson(Map<String, dynamic> json) =>
      PanelDatapointItem(
        id: (json['id'] as num?)?.toInt() ?? 0,
        panelId: (json['panel_id'] as num?)?.toInt() ?? 0,
        row: (json['row_number'] as num?)?.toInt() ?? 1,
        column: (json['column_number'] as num?)?.toInt() ?? 1,
        datapointId: (json['datapoint_id'] as num?)?.toInt() ?? 0,
        datapointName: (json['datapoint_name'] ?? '').toString(),
        unit: (json['unit'] ?? '').toString(),
        displayName: (json['display_name'] ?? '').toString(),
        currentValue: (json['current_value'] ?? '').toString(),
        telemetryTimestamp: (json['telemetry_timestamp'] ?? '').toString(),
        deviceOperationalStatus:
            (json['device_operational_status'] ?? 'Unknown').toString(),
        indicatorFlagColor: (json['indicator_flag_color'] ?? '').toString(),
        indicatorDotColor: (json['indicator_dot_color'] ?? '').toString(),
        indicatorIcon: (json['indicator_icon'] ?? '').toString(),
        indicatorRangeName: (json['indicator_range_name'] ?? '').toString(),
        lastIndicatorRangeName: (json['last_indicator_range_name'] ?? '')
            .toString(),
        notificationCount:
            int.tryParse('${json['notification_count'] ?? 0}') ?? 0,
        showNotificationIcon:
            json['show_notification_icon'] == true ||
            json['show_notification_icon'] == 1 ||
            json['show_notification_icon'] == '1',
        enableGraphHistory:
            json['enable_graph_history'] == true ||
            json['enable_graph_history'] == 1 ||
            json['enable_graph_history'] == '1',
        showValue:
            json['show_value'] == true ||
            json['show_value'] == 1 ||
            json['show_value'] == '1',
        showIndicators:
            json['show_indicators'] == true ||
            json['show_indicators'] == 1 ||
            json['show_indicators'] == '1',
        noteId: (json['note_id'] as num?)?.toInt(),
        noteText: (json['note_text'] ?? '').toString(),
        noteBackgroundColor: (json['note_background_color'] ?? '').toString(),
        colspan: (json['colspan'] as num?)?.toInt() ?? 1,
        rowspan: (json['rowspan'] as num?)?.toInt() ?? 1,
        elementType:
            (json['element_type'] ??
                    (json['note_id'] != null ? 'Note' : 'Datapoint'))
                .toString(),
      );
}

class DashboardPanelItem {
  DashboardPanelItem({
    required this.id,
    required this.name,
    required this.description,
    required this.status,
    required this.maxRows,
    required this.maxColumns,
    required this.showStatistics,
    required this.displayOrder,
    required this.datapoints,
  });
  final int id;
  final String name;
  final String description;
  final String status;
  final int maxRows;
  final int maxColumns;
  final bool showStatistics;
  final int displayOrder;
  final List<PanelDatapointItem> datapoints;

  factory DashboardPanelItem.fromJson(Map<String, dynamic> json) =>
      DashboardPanelItem(
        id: (json['id'] as num?)?.toInt() ?? 0,
        name: (json['name'] ?? '').toString(),
        description: (json['description'] ?? '').toString(),
        status: (json['status'] ?? 'Active').toString(),
        maxRows: (json['max_rows'] as num?)?.toInt() ?? 1,
        maxColumns: (json['max_columns'] as num?)?.toInt() ?? 1,
        showStatistics:
            json['show_statistics'] == true ||
            json['show_statistics'] == 1 ||
            json['show_statistics'] == '1',
        displayOrder: (json['display_order'] as num?)?.toInt() ?? 1,
        datapoints: ((json['datapoints'] as List?) ?? [])
            .map(
              (item) =>
                  PanelDatapointItem.fromJson(item as Map<String, dynamic>),
            )
            .toList(),
      );
}

class DashboardItem {
  DashboardItem({
    required this.id,
    required this.name,
    required this.isDefault,
    required this.status,
    required this.updateInterval,
    required this.hidePanelDescription,
    required this.showDatapointTimestamp,
    required this.showIndicators,
    required this.showDatapointValue,
    required this.showDatapointIndicatorRangeName,
    required this.isPublic,
    required this.slug,
    required this.panels,
  });
  final int id;
  final String name;
  final bool isDefault;
  final String status;
  final int updateInterval;
  final bool hidePanelDescription;
  final bool showDatapointTimestamp;
  final bool showIndicators;
  final bool showDatapointValue;
  final bool showDatapointIndicatorRangeName;
  final bool isPublic;
  final String slug;
  final List<DashboardPanelItem> panels;

  factory DashboardItem.fromJson(Map<String, dynamic> json) => DashboardItem(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: (json['name'] ?? '').toString(),
    isDefault:
        json['is_default'] == true ||
        json['is_default'] == 1 ||
        json['is_default'] == '1',
    status: (json['status'] ?? 'active').toString(),
    updateInterval: (json['update_interval'] as num?)?.toInt() ?? 180,
    hidePanelDescription:
        json['hide_panel_description'] == true ||
        json['hide_panel_description'] == 1 ||
        json['hide_panel_description'] == '1',
    showDatapointTimestamp:
        json['show_datapoint_timestamp'] == true ||
        json['show_datapoint_timestamp'] == 1 ||
        json['show_datapoint_timestamp'] == '1',
    showIndicators:
        json['show_indicators'] == true ||
        json['show_indicators'] == 1 ||
        json['show_indicators'] == '1',
    showDatapointValue:
        json['show_datapoint_value'] == true ||
        json['show_datapoint_value'] == 1 ||
        json['show_datapoint_value'] == '1',
    showDatapointIndicatorRangeName:
        json['show_datapoint_indicator_range_name'] == true ||
        json['show_datapoint_indicator_range_name'] == 1 ||
        json['show_datapoint_indicator_range_name'] == '1',
    isPublic:
        json['is_public'] == true ||
        json['is_public'] == 1 ||
        json['is_public'] == '1',
    slug: (json['slug'] ?? '').toString(),
    panels: ((json['panels'] as List?) ?? [])
        .map(
          (item) => DashboardPanelItem.fromJson(item as Map<String, dynamic>),
        )
        .toList(),
  );
}

String formatLastSeen(String value) {
  if (value.trim().isEmpty) return '-';
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return value;
  final local = parsed.toLocal();
  String twoDigits(int number) => number.toString().padLeft(2, '0');
  return '${local.year}-${twoDigits(local.month)}-${twoDigits(local.day)} '
      '${twoDigits(local.hour)}:${twoDigits(local.minute)}';
}

String dashboardSlugFromName(String name) {
  var slug = name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
  slug = slug.replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.length > 15
      ? slug.substring(0, 15).replaceFirst(RegExp(r'-+$'), '')
      : slug;
}

String publicDashboardUrl(String slug) => Uri.base.resolve('/$slug').toString();

Widget operationalStatusCell(String status) {
  final normalized = status.trim().toLowerCase();
  final background = switch (normalized) {
    'online' => Colors.green.shade100,
    'offline' => Colors.brown.shade100,
    'manual' => Colors.yellow.shade200,
    _ => Colors.grey.shade200,
  };
  final foreground = switch (normalized) {
    'online' => Colors.green.shade900,
    'offline' => Colors.brown.shade900,
    'manual' => Colors.orange.shade900,
    _ => Colors.grey.shade800,
  };
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      status,
      style: TextStyle(color: foreground, fontWeight: FontWeight.w600),
    ),
  );
}

class ApiClient {
  ApiClient({String? baseUrl})
    : baseUrl =
          baseUrl ??
          const String.fromEnvironment(
            'ALERTCAT_API_URL',
            defaultValue: 'http://localhost:8000',
          );
  final String baseUrl;

  Uri _buildUri(String path, Map<String, String>? query) {
    final cleanPath = path.replaceFirst(RegExp(r'^/+'), '');
    final configuredBase = baseUrl.trim();

    // A blank or "/" API URL means the API is served by the same origin.
    // Resolve it from the current browser URL so it becomes /api/login,
    // never //api/login.
    final uri = configuredBase.isEmpty || configuredBase == '/'
        ? Uri.base.resolve('/$cleanPath')
        : Uri.parse(
            '${configuredBase.replaceFirst(RegExp(r'/+$'), '')}/$cleanPath',
          );

    return uri.replace(queryParameters: query);
  }

  Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    Map<String, String>? query,
  }) async {
    final uri = _buildUri(path, query);
    final headers = {'Content-Type': 'application/json'};
    final response = switch (method) {
      'POST' => await http.post(
        uri,
        headers: headers,
        body: jsonEncode(body ?? {}),
      ),
      'PUT' => await http.put(
        uri,
        headers: headers,
        body: jsonEncode(body ?? {}),
      ),
      'DELETE' => await http.delete(uri, headers: headers),
      _ => await http.get(uri),
    };
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode >= 400)
      throw Exception(data['error'] ?? 'Request failed');
    return data;
  }

  Future<User> login(String email, String password) async => User.fromJson(
    (await request(
      'api/login',
      method: 'POST',
      body: {'email': email, 'password': password},
    ))['user'],
  );
  Future<String> register(Map<String, dynamic> data) async =>
      ((await request('api/register', method: 'POST', body: data))['message'] ??
              '')
          .toString();
  Future<String> operatorInvitationEmail(String token) async =>
      ((await request(
                'api/operator-invitation',
                query: {'token': token},
              ))['email'] ??
              '')
          .toString();
  Future<String> forgotPassword(String email) async =>
      ((await request(
                'api/forgot-password',
                method: 'POST',
                body: {'email': email},
              ))['message'] ??
              '')
          .toString();
  Future<String> resetPassword(String token, String password) async =>
      ((await request(
                'api/reset-password',
                method: 'POST',
                body: {'token': token, 'password': password},
              ))['message'] ??
              '')
          .toString();
  Future<List<User>> users({
    String q = '',
    int page = 1,
    String sort = 'created_at',
    bool descending = true,
  }) async =>
      ((await request(
                'api/users',
                query: {
                  'q': q,
                  'page': '$page',
                  'sort': sort,
                  'direction': descending ? 'desc' : 'asc',
                },
              ))['users']
              as List)
          .map((u) => User.fromJson(u))
          .toList();
  Future<User> createUser(Map<String, dynamic> data) async => User.fromJson(
    (await request('api/users', method: 'POST', body: data))['user'],
  );
  Future<User> updateUser(int id, Map<String, dynamic> data) async =>
      User.fromJson(
        (await request('api/users/$id', method: 'PUT', body: data))['user'],
      );
  Future<void> deleteUser(int id) async {
    await request('api/users/$id', method: 'DELETE');
  }

  Future<Map<String, dynamic>> operators() async =>
      await request('api/operators');
  Future<void> inviteOperator(String email) async =>
      await request('api/operators', method: 'POST', body: {'email': email});
  Future<void> updateOperatorAccess(int id, String access) async =>
      await request(
        'api/operators/$id',
        method: 'PUT',
        body: {'operator_access': access},
      );
  Future<void> disableOperator(int id) async =>
      await request('api/operators/$id/disable', method: 'PUT');
  Future<void> deleteOperator(int id) async =>
      await request('api/operators/$id', method: 'DELETE');
  Future<void> deleteOperatorInvitation(int id) async =>
      await request('api/operators/invitations/$id', method: 'DELETE');

  Future<List<DirectoryItem>> directory(
    String kind, {
    String q = '',
    String sort = 'name',
    bool descending = false,
  }) async =>
      ((await request(
                'api/$kind',
                query: {
                  'q': q,
                  'sort': sort,
                  'direction': descending ? 'desc' : 'asc',
                },
              ))['items']
              as List)
          .map((item) => DirectoryItem.fromJson(item))
          .toList();
  Future<DirectoryItem> createDirectory(
    String kind,
    String name,
    String description,
  ) async => DirectoryItem.fromJson(
    (await request(
      'api/$kind',
      method: 'POST',
      body: {'name': name, 'description': description},
    ))['item'],
  );
  Future<DirectoryItem> updateDirectory(
    String kind,
    int id,
    String name,
    String description,
  ) async => DirectoryItem.fromJson(
    (await request(
      'api/$kind/$id',
      method: 'PUT',
      body: {'name': name, 'description': description},
    ))['item'],
  );
  Future<void> deleteDirectory(String kind, int id) async {
    await request('api/$kind/$id', method: 'DELETE');
  }

  Future<Map<String, dynamic>> directoryRelations(String kind, int id) async =>
      await request(
        'api/$kind/$id/${kind == 'groups'
            ? 'devices'
            : kind == 'locations'
            ? 'groups'
            : 'locations'}',
      );
  Future<void> addDirectoryRelation(String kind, int id, int childId) async =>
      await request(
        'api/$kind/$id/${kind == 'groups'
            ? 'devices'
            : kind == 'locations'
            ? 'groups'
            : 'locations'}',
        method: 'POST',
        body: {'id': childId},
      );
  Future<void> removeDirectoryRelation(
    String membershipPath,
    int membershipId,
  ) async =>
      await request('api/$membershipPath/$membershipId', method: 'DELETE');

  Future<List<ContactItem>> contacts({String q = ''}) async =>
      ((await request('api/contacts', query: {'q': q}))['items'] as List)
          .map((item) => ContactItem.fromJson(item))
          .toList();
  Future<ContactItem> createContact(Map<String, dynamic> data) async =>
      ContactItem.fromJson(
        (await request('api/contacts', method: 'POST', body: data))['item'],
      );
  Future<ContactItem> updateContact(int id, Map<String, dynamic> data) async =>
      ContactItem.fromJson(
        (await request('api/contacts/$id', method: 'PUT', body: data))['item'],
      );
  Future<void> deleteContact(int id) async =>
      request('api/contacts/$id', method: 'DELETE');

  Future<List<ContactGroupItem>> contactGroups({String q = ''}) async =>
      ((await request('api/contact-groups', query: {'q': q}))['items'] as List)
          .map((item) => ContactGroupItem.fromJson(item))
          .toList();
  Future<ContactGroupItem> createContactGroup(
    Map<String, dynamic> data,
  ) async => ContactGroupItem.fromJson(
    (await request('api/contact-groups', method: 'POST', body: data))['item'],
  );
  Future<ContactGroupItem> updateContactGroup(
    int id,
    Map<String, dynamic> data,
  ) async => ContactGroupItem.fromJson(
    (await request(
      'api/contact-groups/$id',
      method: 'PUT',
      body: data,
    ))['item'],
  );
  Future<void> deleteContactGroup(int id) async =>
      request('api/contact-groups/$id', method: 'DELETE');
  Future<List<ContactItem>> groupContacts(int id) async =>
      ((await request('api/contact-groups/$id/contacts'))['items'] as List)
          .map((item) => ContactItem.fromJson(item))
          .toList();
  Future<void> addGroupContact(int groupId, int contactId) async => request(
    'api/contact-groups/$groupId/contacts',
    method: 'POST',
    body: {'contact_id': contactId},
  );
  Future<void> removeGroupContact(int membershipId) async =>
      request('api/contact-group-contacts/$membershipId', method: 'DELETE');

  Future<List<PeriodItem>> periods({String q = ''}) async =>
      ((await request('api/periods', query: {'q': q}))['items'] as List)
          .map((item) => PeriodItem.fromJson(item))
          .toList();
  Future<PeriodItem> createPeriod(Map<String, dynamic> data) async =>
      PeriodItem.fromJson(
        (await request('api/periods', method: 'POST', body: data))['item'],
      );
  Future<void> updatePeriod(int id, Map<String, dynamic> data) async =>
      request('api/periods/$id', method: 'PUT', body: data);
  Future<void> deletePeriod(int id) async =>
      request('api/periods/$id', method: 'DELETE');
  Future<PeriodDayTimeItem> addPeriodDayTime(
    int periodId,
    Map<String, dynamic> data,
  ) async => PeriodDayTimeItem.fromJson(
    (await request(
      'api/periods/$periodId/day-times',
      method: 'POST',
      body: data,
    ))['item'],
  );
  Future<void> updatePeriodDayTime(int id, Map<String, dynamic> data) async =>
      request('api/period-day-times/$id', method: 'PUT', body: data);
  Future<void> deletePeriodDayTime(int id) async =>
      request('api/period-day-times/$id', method: 'DELETE');

  Future<List<NotificationProfileItem>> notificationProfiles({
    String q = '',
  }) async =>
      ((await request('api/notification-profiles', query: {'q': q}))['items']
              as List)
          .map((item) => NotificationProfileItem.fromJson(item))
          .toList();
  Future<NotificationProfileItem> createNotificationProfile(
    Map<String, dynamic> data,
  ) async => NotificationProfileItem.fromJson(
    (await request(
      'api/notification-profiles',
      method: 'POST',
      body: data,
    ))['item'],
  );
  Future<NotificationProfileItem> updateNotificationProfile(
    int id,
    Map<String, dynamic> data,
  ) async => NotificationProfileItem.fromJson(
    (await request(
      'api/notification-profiles/$id',
      method: 'PUT',
      body: data,
    ))['item'],
  );
  Future<void> deleteNotificationProfile(int id) async =>
      request('api/notification-profiles/$id', method: 'DELETE');

  Future<List<DeviceItem>> devices({
    String q = '',
    String sort = 'name',
    bool descending = false,
  }) async =>
      ((await request(
                'api/devices',
                query: {
                  'q': q,
                  'sort': sort,
                  'direction': descending ? 'desc' : 'asc',
                },
              ))['items']
              as List)
          .map((item) => DeviceItem.fromJson(item))
          .toList();
  Future<DeviceItem> createDevice(Map<String, dynamic> data) async =>
      DeviceItem.fromJson(
        (await request('api/devices', method: 'POST', body: data))['item'],
      );
  Future<DeviceItem> updateDevice(int id, Map<String, dynamic> data) async =>
      DeviceItem.fromJson(
        (await request('api/devices/$id', method: 'PUT', body: data))['item'],
      );
  Future<void> deleteDevice(int id) async {
    await request('api/devices/$id', method: 'DELETE');
  }

  Future<Map<String, dynamic>?> lastDeviceTelemetry(int id) async {
    final item = (await request('api/devices/$id/last-telemetry'))['item'];
    return item is Map<String, dynamic> ? item : null;
  }

  Future<Map<String, dynamic>> addManualTelemetry(
    int id,
    Map<String, dynamic> data,
  ) async =>
      (await request(
            'api/devices/$id/telemetry',
            method: 'POST',
            body: data,
          ))['item']
          as Map<String, dynamic>;
  Future<void> deleteDeviceTelemetry(int deviceId, int telemetryId) async =>
      request('api/devices/$deviceId/telemetry/$telemetryId', method: 'DELETE');
  Future<Map<String, dynamic>> updateManualTelemetry(
    int deviceId,
    int telemetryId,
    Map<String, dynamic> data,
  ) async =>
      (await request(
            'api/devices/$deviceId/telemetry/$telemetryId',
            method: 'PUT',
            body: data,
          ))['item']
          as Map<String, dynamic>;

  Future<List<DeviceProfileItem>> deviceProfiles({
    String q = '',
    String sort = 'name',
    bool descending = false,
  }) async =>
      ((await request(
                'api/device-profiles',
                query: {
                  'q': q,
                  'sort': sort,
                  'direction': descending ? 'desc' : 'asc',
                },
              ))['items']
              as List)
          .map((item) => DeviceProfileItem.fromJson(item))
          .toList();

  Future<DeviceProfileItem> createDeviceProfile(
    Map<String, dynamic> data,
  ) async => DeviceProfileItem.fromJson(
    (await request('api/device-profiles', method: 'POST', body: data))['item'],
  );

  Future<DeviceProfileItem> updateDeviceProfile(
    int id,
    Map<String, dynamic> data,
  ) async => DeviceProfileItem.fromJson(
    (await request(
      'api/device-profiles/$id',
      method: 'PUT',
      body: data,
    ))['item'],
  );

  Future<void> deleteDeviceProfile(int id) async {
    await request('api/device-profiles/$id', method: 'DELETE');
  }

  Future<List<DatapointItem>> datapoints({
    String q = '',
    String sort = 'name',
    bool descending = false,
  }) async =>
      ((await request(
                'api/datapoints',
                query: {
                  'q': q,
                  'sort': sort,
                  'direction': descending ? 'desc' : 'asc',
                },
              ))['items']
              as List)
          .map((item) => DatapointItem.fromJson(item))
          .toList();

  Future<List<String>> telemetryKeys(int deviceId) async =>
      ((await request('api/datapoints/$deviceId'))['keys'] as List)
          .map((key) => key.toString())
          .toList();

  Future<DatapointItem> createDatapoint(Map<String, dynamic> data) async =>
      DatapointItem.fromJson(
        (await request('api/datapoints', method: 'POST', body: data))['item'],
      );

  Future<DatapointItem> updateDatapoint(
    int id,
    Map<String, dynamic> data,
  ) async => DatapointItem.fromJson(
    (await request('api/datapoints/$id', method: 'PUT', body: data))['item'],
  );

  Future<void> deleteDatapoint(int id) async {
    await request('api/datapoints/$id', method: 'DELETE');
  }

  Future<List<Map<String, dynamic>>> datapointHistory(
    int id,
    String period,
  ) async =>
      ((await request(
                'api/datapoints/$id/history',
                query: {'period': period},
              ))['items']
              as List)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();

  Future<List<PanelItem>> panels({
    String q = '',
    String sort = 'name',
    bool descending = false,
  }) async =>
      ((await request(
                'api/panels',
                query: {
                  'q': q,
                  'sort': sort,
                  'direction': descending ? 'desc' : 'asc',
                },
              ))['items']
              as List)
          .map((item) => PanelItem.fromJson(item))
          .toList();

  Future<PanelItem> createPanel(Map<String, dynamic> data) async =>
      PanelItem.fromJson(
        (await request('api/panels', method: 'POST', body: data))['item'],
      );

  Future<PanelItem> updatePanel(int id, Map<String, dynamic> data) async =>
      PanelItem.fromJson(
        (await request('api/panels/$id', method: 'PUT', body: data))['item'],
      );

  Future<void> deletePanel(int id) async {
    await request('api/panels/$id', method: 'DELETE');
  }

  Future<List<IndicatorItem>> indicators({
    String q = '',
    String sort = 'name',
    bool descending = false,
  }) async =>
      ((await request(
                'api/indicators',
                query: {
                  'q': q,
                  'sort': sort,
                  'direction': descending ? 'desc' : 'asc',
                },
              ))['items']
              as List)
          .map((item) => IndicatorItem.fromJson(item as Map<String, dynamic>))
          .toList();

  Future<IndicatorItem> createIndicator(Map<String, dynamic> data) async =>
      IndicatorItem.fromJson(
        (await request('api/indicators', method: 'POST', body: data))['item'],
      );

  Future<IndicatorItem> updateIndicator(
    int id,
    Map<String, dynamic> data,
  ) async => IndicatorItem.fromJson(
    (await request('api/indicators/$id', method: 'PUT', body: data))['item'],
  );

  Future<void> deleteIndicator(int id) async {
    await request('api/indicators/$id', method: 'DELETE');
  }

  Future<List<NoteItem>> notes({
    String q = '',
    String sort = 'name',
    bool descending = false,
  }) async =>
      ((await request(
                'api/notes',
                query: {
                  'q': q,
                  'sort': sort,
                  'direction': descending ? 'desc' : 'asc',
                },
              ))['items']
              as List)
          .map((item) => NoteItem.fromJson(item as Map<String, dynamic>))
          .toList();
  Future<NoteItem> createNote(Map<String, dynamic> data) async =>
      NoteItem.fromJson(
        (await request('api/notes', method: 'POST', body: data))['item'],
      );
  Future<void> updateNote(int id, Map<String, dynamic> data) async =>
      request('api/notes/$id', method: 'PUT', body: data);
  Future<void> deleteNote(int id) async =>
      request('api/notes/$id', method: 'DELETE');

  Future<IndicatorRangeItem> createIndicatorRange(
    int indicatorId,
    Map<String, dynamic> data,
  ) async => IndicatorRangeItem.fromJson(
    (await request(
      'api/indicators/$indicatorId/ranges',
      method: 'POST',
      body: data,
    ))['item'],
  );

  Future<IndicatorRangeItem> updateIndicatorRange(
    int id,
    Map<String, dynamic> data,
  ) async => IndicatorRangeItem.fromJson(
    (await request(
      'api/indicator-ranges/$id',
      method: 'PUT',
      body: data,
    ))['item'],
  );

  Future<void> deleteIndicatorRange(int id) async {
    await request('api/indicator-ranges/$id', method: 'DELETE');
  }

  Future<List<PanelDatapointItem>> panelDatapoints(int panelId) async =>
      ((await request('api/panels/$panelId/datapoints'))['items'] as List)
          .map((item) => PanelDatapointItem.fromJson(item))
          .toList();

  Future<PanelDatapointItem> setPanelDatapoint(
    int panelId,
    Map<String, dynamic> data,
  ) async => PanelDatapointItem.fromJson(
    (await request(
      'api/panels/$panelId/datapoints',
      method: 'POST',
      body: data,
    ))['item'],
  );

  Future<void> deletePanelDatapoint(int id) async {
    await request('api/panel-datapoints/$id', method: 'DELETE');
  }

  Future<List<DashboardItem>> dashboards() async =>
      ((await request('api/dashboards'))['items'] as List)
          .map((item) => DashboardItem.fromJson(item as Map<String, dynamic>))
          .toList();

  Future<DashboardItem> publicDashboard(String slug) async =>
      DashboardItem.fromJson(
        (await request('api/public-dashboard', query: {'slug': slug}))['item'],
      );

  Future<bool> publicDashboardSearchEnabled() async {
    final response = await request('api/public-dashboard-search');
    return response['enabled'] == true ||
        response['enabled'] == 1 ||
        response['enabled'] == '1';
  }

  Future<bool> systemPublicDashboardSearchEnabled() async {
    final settings = (await request('api/system-settings'))['settings'];
    return settings is Map &&
        (settings['enable_public_dashboard_search'] == true ||
            settings['enable_public_dashboard_search'] == 1 ||
            settings['enable_public_dashboard_search'] == '1');
  }

  Future<void> updatePublicDashboardSearchEnabled(bool enabled) async {
    await request(
      'api/system-settings',
      method: 'PUT',
      body: {'enable_public_dashboard_search': enabled},
    );
  }

  Future<List<PublicDashboardSearchResult>> searchPublicDashboards(
    String query,
  ) async =>
      ((await request(
                'api/public-dashboard-search',
                query: {'q': query},
              ))['items']
              as List)
          .map(
            (item) => PublicDashboardSearchResult.fromJson(
              item as Map<String, dynamic>,
            ),
          )
          .toList();

  Future<void> createDashboard(Map<String, dynamic> data) async {
    await request('api/dashboards', method: 'POST', body: data);
  }

  Future<void> updateDashboard(int id, Map<String, dynamic> data) async {
    await request('api/dashboards/$id', method: 'PUT', body: data);
  }

  Future<void> deleteDashboard(int id) async {
    await request('api/dashboards/$id', method: 'DELETE');
  }

  Future<AlertPageData> alerts({String q = '', int page = 1}) async =>
      AlertPageData.fromJson(
        await request('api/alerts', query: {'q': q, 'page': '$page'}),
      );

  Future<void> clearAlerts() async {
    await request('api/alerts', method: 'DELETE');
  }
}

class AlertCatApp extends StatefulWidget {
  const AlertCatApp({super.key});
  @override
  State<AlertCatApp> createState() => _AppState();
}

class _AppState extends State<AlertCatApp> {
  AppPage page = AppPage.home;
  String? publicSlug;
  User? current;
  final users = <User>[
    User(
      id: 1,
      name: 'Sho Maglasang',
      email: 'sho.maglasang@gmail.com',
      role: Role.administrator,
      created: DateTime(2026, 10, 26),
    ),
  ];
  final api = ApiClient();
  @override
  void initState() {
    super.initState();
    if (Uri.base.queryParameters['reset_token']?.isNotEmpty == true) {
      page = AppPage.resetPassword;
    } else if (Uri.base.queryParameters['invite_token']?.isNotEmpty == true) {
      page = AppPage.register;
    } else {
      final segments = Uri.base.pathSegments;
      const reserved = {
        'api',
        'login',
        'register',
        'forgot-password',
        'reset-password',
        'users',
        'systems',
      };
      if (segments.length == 1 &&
          segments.first.isNotEmpty &&
          !reserved.contains(segments.first.toLowerCase())) {
        publicSlug = segments.first;
        page = AppPage.publicDashboard;
      }
    }
  }

  Future<void> _loadUsers() async {
    try {
      final loaded = await api.users();
      if (mounted)
        setState(() {
          users
            ..clear()
            ..addAll(loaded);
        });
    } catch (_) {}
  }

  void go(AppPage value) => setState(() => page = value);
  void openPublicDashboard(String slug) => setState(() {
    publicSlug = slug;
    page = AppPage.publicDashboard;
  });
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Al3rtCat',
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: blue),
      scaffoldBackgroundColor: const Color(0xfff7fafc),
    ),
    home: Scaffold(
      body: Shell(
        user: current,
        go: go,
        api: api,
        showPublicSearch: current == null && page == AppPage.home,
        openPublicDashboard: openPublicDashboard,
        logout: () => setState(() {
          current = null;
          page = AppPage.home;
        }),
        child: body(),
      ),
    ),
  );
  Widget body() => switch (page) {
    AppPage.home => Home(go: go),
    AppPage.help => const BasicPage(
      title: 'Help center',
      text: 'AlertCat helps teams manage devices and respond to alerts.',
    ),
    AppPage.login => Login(
      users: users,
      api: api,
      onLogin: (u) => setState(() {
        current = u;
        if (u.role == Role.administrator) _loadUsers();
        page = AppPage.dashboard;
      }),
      go: go,
    ),
    AppPage.register => Register(
      api: api,
      go: go,
      inviteToken: Uri.base.queryParameters['invite_token'],
    ),
    AppPage.forgotPassword => ForgotPassword(api: api, go: go),
    AppPage.resetPassword => ResetPassword(
      api: api,
      token: Uri.base.queryParameters['reset_token'] ?? '',
      go: go,
    ),
    AppPage.dashboard => Dashboard(user: current!, api: api),
    AppPage.publicDashboard => Dashboard(
      user: User(
        id: 0,
        name: '',
        email: '',
        role: Role.networkAdmin,
        created: DateTime(1970),
      ),
      api: api,
      publicSlug: publicSlug,
    ),
    AppPage.account => Account(user: current!),
    AppPage.users =>
      current?.role == Role.administrator
          ? UserManagement(users: users, api: api, onChanged: _loadUsers)
          : const BasicPage(
              title: 'Access denied',
              text: 'Administrator access is required.',
            ),
    AppPage.systems =>
      current?.role == Role.administrator
          ? SystemsPage(api: api)
          : const BasicPage(
              title: 'Access denied',
              text: 'Administrator access is required.',
            ),
    AppPage.devices => DeviceManagement(api: api),
    AppPage.groups => DirectoryPage(
      key: const ValueKey('groups'),
      kind: 'groups',
      title: 'Groups',
      singular: 'Group',
      icon: Icons.folder_copy_outlined,
      api: api,
      relationChildTitle: 'Devices',
    ),
    AppPage.locations => DirectoryPage(
      key: const ValueKey('locations'),
      kind: 'locations',
      title: 'Locations',
      singular: 'Location',
      icon: Icons.location_on_outlined,
      api: api,
      relationChildTitle: 'Device Groups',
    ),
    AppPage.networks => DirectoryPage(
      key: const ValueKey('networks'),
      kind: 'networks',
      title: 'Networks',
      singular: 'Network',
      icon: Icons.lan_outlined,
      api: api,
      relationChildTitle: 'Device Locations',
    ),
    AppPage.profiles => DeviceProfilesPage(api: api),
    AppPage.monitors => DatapointsPage(api: api),
    AppPage.datapoints => DatapointsPage(api: api),
    AppPage.panels => PanelsPage(api: api),
    AppPage.indicators => IndicatorsPage(api: api),
    AppPage.notes => NotesPage(api: api),
    AppPage.contacts => ContactsPage(api: api),
    AppPage.contactGroups => ContactGroupsPage(api: api),
    AppPage.periods => PeriodsPage(api: api),
    AppPage.notificationProfiles => NotificationProfilesPage(api: api),
    AppPage.alerts => AlertsPage(api: api),
    AppPage.operators =>
      current != null &&
              (current!.role == Role.administrator ||
                  current!.role == Role.networkAdmin)
          ? OperatorsPage(api: api)
          : const BasicPage(
              title: 'Access denied',
              text: 'Administrator or Network Admin access is required.',
            ),
  };
}

class Shell extends StatelessWidget {
  const Shell({
    super.key,
    required this.user,
    required this.go,
    required this.api,
    required this.showPublicSearch,
    required this.openPublicDashboard,
    required this.logout,
    required this.child,
  });
  final User? user;
  final ValueChanged<AppPage> go;
  final ApiClient api;
  final bool showPublicSearch;
  final ValueChanged<String> openPublicDashboard;
  final VoidCallback logout;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 700;
    return Column(
      children: [
        Container(
          color: navy,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 15),
              child: Row(
                children: [
                  InkWell(
                    onTap: () =>
                        go(user == null ? AppPage.home : AppPage.dashboard),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Al3rtCat',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '- overlaynetworks -',
                          style: TextStyle(
                            color: Color(0xffb8c9df),
                            fontSize: 12.9,
                            fontWeight: FontWeight.w400,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (showPublicSearch) ...[
                    const SizedBox(width: 28),
                    PublicDashboardSearch(
                      api: api,
                      onSelected: openPublicDashboard,
                    ),
                  ],
                  const Spacer(),
                  if (compact)
                    PopupMenuButton<AppPage>(
                      icon: const Icon(Icons.menu, color: Colors.white),
                      onSelected: go,
                      itemBuilder: (_) => _mobileMenu(),
                    )
                  else
                    ..._desktop(),
                ],
              ),
            ),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }

  List<Widget> _desktop() {
    if (user == null) {
      return [
        TextButton(
          onPressed: () => go(AppPage.help),
          child: const Text('Help', style: TextStyle(color: Colors.white)),
        ),
        TextButton(
          onPressed: () => go(AppPage.login),
          child: const Text('Login', style: TextStyle(color: Colors.white)),
        ),
        TextButton(
          onPressed: () => go(AppPage.register),
          child: const Text('Register', style: TextStyle(color: Colors.white)),
        ),
      ];
    }
    return [
      link('Dashboard', AppPage.dashboard),
      PopupMenuButton<AppPage>(
        tooltip: 'Monitors',
        onSelected: go,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Text('Monitors', style: TextStyle(color: Colors.white)),
        ),
        itemBuilder: (_) => const [
          PopupMenuItem(value: AppPage.datapoints, child: Text('Datapoints')),
          PopupMenuItem(value: AppPage.panels, child: Text('Panels')),
          PopupMenuItem(value: AppPage.indicators, child: Text('Indicators')),
          PopupMenuItem(value: AppPage.notes, child: Text('Notes')),
        ],
      ),
      PopupMenuButton<AppPage>(
        tooltip: 'Devices',
        onSelected: go,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Text('Devices', style: TextStyle(color: Colors.white)),
        ),
        itemBuilder: (_) => const [
          PopupMenuItem(value: AppPage.devices, child: Text('List')),
          PopupMenuItem(value: AppPage.groups, child: Text('Groups')),
          PopupMenuItem(value: AppPage.locations, child: Text('Locations')),
          PopupMenuItem(value: AppPage.networks, child: Text('Networks')),
          PopupMenuItem(value: AppPage.profiles, child: Text('Profiles')),
        ],
      ),
      PopupMenuButton<AppPage>(
        tooltip: 'Notifications',
        onSelected: go,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Text('Notifications', style: TextStyle(color: Colors.white)),
        ),
        itemBuilder: (_) => const [
          PopupMenuItem(value: AppPage.contacts, child: Text('Contacts')),
          PopupMenuItem(
            value: AppPage.contactGroups,
            child: Text('Contact Groups'),
          ),
          PopupMenuItem(value: AppPage.periods, child: Text('Periods')),
          PopupMenuItem(
            value: AppPage.notificationProfiles,
            child: Text('Profiles'),
          ),
        ],
      ),
      link('Alerts', AppPage.alerts),
      if (user!.role == Role.administrator || user!.role == Role.networkAdmin)
        PopupMenuButton<AppPage>(
          tooltip: 'Manage',
          onSelected: go,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text('Manage', style: TextStyle(color: Colors.white)),
          ),
          itemBuilder: (_) => const [
            PopupMenuItem(value: AppPage.operators, child: Text('Operators')),
          ],
        ),
      if (user!.role == Role.administrator)
        PopupMenuButton<AppPage>(
          tooltip: 'Admin',
          onSelected: go,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Text('Admin', style: TextStyle(color: Colors.white)),
          ),
          itemBuilder: (_) => const [
            PopupMenuItem(value: AppPage.users, child: Text('Users')),
            PopupMenuItem(value: AppPage.systems, child: Text('Systems')),
          ],
        ),
      PopupMenuButton<String>(
        onSelected: (v) => v == 'logout' ? logout() : go(AppPage.account),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(user!.name, style: const TextStyle(color: Colors.white)),
        ),
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'account', child: Text('Account')),
          PopupMenuItem(value: 'logout', child: Text('Logout')),
        ],
      ),
    ];
  }

  Widget link(String text, AppPage target) => TextButton(
    onPressed: () => go(target),
    child: Text(text, style: const TextStyle(color: Colors.white)),
  );
  List<PopupMenuEntry<AppPage>> _menu() => [
    const PopupMenuItem(value: AppPage.dashboard, child: Text('Dashboard')),
    const PopupMenuItem(
      value: AppPage.datapoints,
      child: Text('Monitors · Datapoints'),
    ),
    const PopupMenuItem(
      value: AppPage.panels,
      child: Text('Monitors · Panels'),
    ),
    const PopupMenuItem(
      value: AppPage.indicators,
      child: Text('Monitors · Indicators'),
    ),
    const PopupMenuItem(value: AppPage.notes, child: Text('Monitors · Notes')),
    const PopupMenuItem(value: AppPage.devices, child: Text('Devices · List')),
    const PopupMenuItem(value: AppPage.groups, child: Text('  ↳ Groups')),
    const PopupMenuItem(value: AppPage.locations, child: Text('  ↳ Locations')),
    const PopupMenuItem(value: AppPage.networks, child: Text('  ↳ Networks')),
    const PopupMenuItem(value: AppPage.profiles, child: Text('  ↳ Profiles')),
    const PopupMenuItem(
      value: AppPage.contacts,
      child: Text('Notifications · Contacts'),
    ),
    const PopupMenuItem(
      value: AppPage.contactGroups,
      child: Text('  ↳ Contact Groups'),
    ),
    const PopupMenuItem(value: AppPage.periods, child: Text('  ↳ Periods')),
    const PopupMenuItem(
      value: AppPage.notificationProfiles,
      child: Text('  ↳ Profiles'),
    ),
    const PopupMenuItem(value: AppPage.alerts, child: Text('Alerts')),
    if (user?.role == Role.administrator || user?.role == Role.networkAdmin)
      const PopupMenuItem(
        value: AppPage.operators,
        child: Text('Manage · Operators'),
      ),
    if (user?.role == Role.administrator) ...[
      const PopupMenuItem(value: AppPage.users, child: Text('Admin · Users')),
      const PopupMenuItem(
        value: AppPage.systems,
        child: Text('Admin · Systems'),
      ),
    ],
    const PopupMenuItem(value: AppPage.account, child: Text('Profile')),
  ];

  List<PopupMenuEntry<AppPage>> _mobileMenu() {
    if (user == null) {
      return const [
        PopupMenuItem(value: AppPage.help, child: Text('Help')),
        PopupMenuItem(value: AppPage.login, child: Text('Login')),
        PopupMenuItem(value: AppPage.register, child: Text('Register')),
      ];
    }
    return _menu();
  }
}

class Frame extends StatelessWidget {
  const Frame({super.key, required this.child, this.title, this.subtitle});
  final Widget child;
  final String? title, subtitle;
  @override
  Widget build(BuildContext c) => SingleChildScrollView(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != null)
                Text(
                  title!,
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 24),
                  child: Text(
                    subtitle!,
                    style: const TextStyle(color: muted, fontSize: 16),
                  ),
                ),
              child,
            ],
          ),
        ),
      ),
    ),
  );
}

class OperatorsPage extends StatefulWidget {
  const OperatorsPage({super.key, required this.api});
  final ApiClient api;
  @override
  State<OperatorsPage> createState() => _OperatorsPageState();
}

class _OperatorsPageState extends State<OperatorsPage> {
  List<OperatorItem> registered = [];
  List<OperatorInvitation> pending = [];
  bool loading = true;
  String? error;
  final invitationEmail = TextEditingController();

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    invitationEmail.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final data = await widget.api.operators();
      if (!mounted) return;
      setState(() {
        registered = ((data['registered'] as List?) ?? [])
            .map((e) => OperatorItem.fromJson(e))
            .toList();
        pending = ((data['pending'] as List?) ?? [])
            .map((e) => OperatorInvitation.fromJson(e))
            .toList();
        error = null;
      });
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    }
    if (mounted) setState(() => loading = false);
  }

  String date(String value) {
    final d = DateTime.tryParse(value)?.toLocal();
    if (d == null) return value;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  Future<void> invite() async {
    final email = invitationEmail.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid email address.')),
      );
      return;
    }
    try {
      await widget.api.inviteOperator(email);
      invitationEmail.clear();
      await load();
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Invitation sent.')));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
    }
  }

  Future<void> editAccess(OperatorItem item) async {
    var access = item.access;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Edit ${item.name}'),
          content: DropdownButtonFormField<String>(
            value: access,
            decoration: const InputDecoration(labelText: 'Access'),
            items: const [
              DropdownMenuItem(value: 'read_only', child: Text('Read-Only')),
              DropdownMenuItem(value: 'read_write', child: Text('Read-Write')),
            ],
            onChanged: (v) {
              if (v != null) setDialogState(() => access = v);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                await widget.api.updateOperatorAccess(item.id, access);
                if (dialogContext.mounted) Navigator.pop(dialogContext, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) load();
  }

  Future<void> disable(OperatorItem item) async {
    await widget.api.disableOperator(item.id);
    load();
  }

  Future<void> deleteRegistered(OperatorItem item) async {
    if (item.status != 'inactive') return;
    await widget.api.deleteOperator(item.id);
    load();
  }

  Future<void> deleteInvitation(OperatorInvitation item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete invitation?'),
        content: Text('Delete the pending invitation for ${item.email}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.api.deleteOperatorInvitation(item.id);
      await load();
    }
  }

  @override
  Widget build(BuildContext context) => Frame(
    title: 'Operators',
    subtitle: 'Manage registered operators and invitations.',
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (error != null)
                    Text(error!, style: const TextStyle(color: Colors.red)),
                  Text(
                    'Registered operators',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('#')),
                        DataColumn(label: Text('Fullname')),
                        DataColumn(label: Text('Email')),
                        DataColumn(label: Text('Joined Date')),
                        DataColumn(label: Text('Last Login')),
                        DataColumn(label: Text('Access')),
                        DataColumn(label: Text('Actions')),
                      ],
                      rows: registered.asMap().entries.map((entry) {
                        final item = entry.value;
                        return DataRow(
                          cells: [
                            DataCell(Text('${entry.key + 1}')),
                            DataCell(Text(item.name)),
                            DataCell(Text(item.email)),
                            DataCell(Text(date(item.joined))),
                            DataCell(
                              Text(
                                item.lastLogin.isEmpty
                                    ? '-'
                                    : date(item.lastLogin),
                              ),
                            ),
                            DataCell(
                              Text(
                                item.access == 'read_write'
                                    ? 'Read-Write'
                                    : 'Read-Only',
                              ),
                            ),
                            DataCell(
                              Row(
                                children: [
                                  IconButton(
                                    tooltip: 'Edit',
                                    icon: const Icon(Icons.edit_outlined),
                                    onPressed: () => editAccess(item),
                                  ),
                                  if (item.status != 'inactive')
                                    IconButton(
                                      tooltip: 'Disable',
                                      icon: const Icon(Icons.block_outlined),
                                      onPressed: () => disable(item),
                                    )
                                  else
                                    IconButton(
                                      tooltip: 'Delete',
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: () => deleteRegistered(item),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Pending operators',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('#')),
                        DataColumn(label: Text('Email')),
                        DataColumn(label: Text('Invited Date')),
                        DataColumn(label: Text('Invitation Link')),
                        DataColumn(label: Text('Actions')),
                      ],
                      rows: pending.asMap().entries.map((entry) {
                        final item = entry.value;
                        return DataRow(
                          cells: [
                            DataCell(Text('${entry.key + 1}')),
                            DataCell(Text(item.email)),
                            DataCell(Text(date(item.invitedAt))),
                            DataCell(
                              IconButton(
                                tooltip: 'Copy invitation link',
                                icon: const Icon(Icons.link),
                                onPressed: () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: item.url),
                                  );
                                  if (context.mounted)
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Invitation link copied.',
                                        ),
                                      ),
                                    );
                                },
                              ),
                            ),
                            DataCell(
                              IconButton(
                                tooltip: 'Delete',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => deleteInvitation(item),
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: invitationEmail,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Operator email address',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      FilledButton.icon(
                        onPressed: invite,
                        icon: const Icon(Icons.send),
                        label: const Text('Send Invitation'),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    ),
  );
}

class AuthFrame extends StatelessWidget {
  const AuthFrame({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
  });
  final String title, subtitle;
  final Widget child;
  @override
  Widget build(BuildContext c) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
                const SizedBox(height: 7),
                Text(subtitle, style: const TextStyle(color: muted)),
                const SizedBox(height: 28),
                child,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class Home extends StatelessWidget {
  const Home({super.key, required this.go});
  final ValueChanged<AppPage> go;
  @override
  Widget build(BuildContext c) => Frame(
    child: Column(
      children: [
        const SizedBox(height: 30),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(42),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(colors: [navy, blue]),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            runSpacing: 28,
            children: [
              const SizedBox(
                width: 520,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'IoT Telemetry & Device Management Platform',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 42,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 14),
                    Text(
                      'Real-time IoT telemetry and fleet monitoring',
                      style: TextStyle(color: Color(0xffd9e9ff), fontSize: 18),
                    ),
                  ],
                ),
              ),
              Column(
                children: [
                  OutlinedButton(
                    onPressed: () => go(AppPage.login),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Sign in'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        const Text(
          'IoT telemetry  ·  Custom dashboard views  ·  Granular alerts',
          style: TextStyle(color: muted, fontSize: 17),
        ),
      ],
    ),
  );
}

class Login extends StatefulWidget {
  const Login({
    super.key,
    required this.users,
    required this.api,
    required this.onLogin,
    required this.go,
  });
  final List<User> users;
  final ApiClient api;
  final ValueChanged<User> onLogin;
  final ValueChanged<AppPage> go;
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final email = TextEditingController(), password = TextEditingController();
  String? error;
  bool busy = false;
  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      widget.onLogin(await widget.api.login(email.text.trim(), password.text));
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => AuthFrame(
    title: 'Welcome back',
    subtitle: 'Sign in to your AlertCat workspace',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: email,
          decoration: const InputDecoration(labelText: 'Email address'),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: password,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Password'),
        ),
        if (error != null)
          Text(error!, style: const TextStyle(color: Colors.red)),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: busy ? null : submit,
          child: Text(busy ? 'Signing in…' : 'Login'),
        ),
        Align(
          alignment: Alignment.center,
          child: TextButton(
            onPressed: () => widget.go(AppPage.forgotPassword),
            child: const Text('Forgot Password?'),
          ),
        ),
      ],
    ),
  );
}

class ForgotPassword extends StatefulWidget {
  const ForgotPassword({super.key, required this.api, required this.go});
  final ApiClient api;
  final ValueChanged<AppPage> go;
  @override
  State<ForgotPassword> createState() => _ForgotPasswordState();
}

class _ForgotPasswordState extends State<ForgotPassword> {
  final email = TextEditingController();
  bool busy = false, submitted = false;
  String? error;
  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => AuthFrame(
    title: submitted ? 'Check your email' : 'Forgot Password',
    subtitle: submitted
        ? 'If an active account exists, a password reset link has been sent.'
        : 'Enter your account email to receive a password reset link.',
    child: submitted
        ? Column(
            children: [
              const Icon(Icons.mark_email_read_outlined, size: 56, color: blue),
              TextButton(
                onPressed: () => widget.go(AppPage.login),
                child: const Text('Back to Login'),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email address'),
              ),
              if (error != null)
                Text(error!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        final value = email.text.trim();
                        if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                            .hasMatch(value)) {
                          setState(
                            () => error = 'Enter a valid email address.',
                          );
                          return;
                        }
                        setState(() {
                          busy = true;
                          error = null;
                        });
                        try {
                          await widget.api.forgotPassword(value);
                          if (mounted) setState(() => submitted = true);
                        } catch (e) {
                          if (mounted)
                            setState(
                              () => error = e.toString().replaceFirst(
                                'Exception: ',
                                '',
                              ),
                            );
                        } finally {
                          if (mounted) setState(() => busy = false);
                        }
                      },
                child: Text(busy ? 'Sending…' : 'Send Reset Link'),
              ),
              Align(
                alignment: Alignment.center,
                child: TextButton(
                  onPressed: () => widget.go(AppPage.login),
                  child: const Text('Back to Login'),
                ),
              ),
            ],
          ),
  );
}

class ResetPassword extends StatefulWidget {
  const ResetPassword({
    super.key,
    required this.api,
    required this.token,
    required this.go,
  });
  final ApiClient api;
  final String token;
  final ValueChanged<AppPage> go;
  @override
  State<ResetPassword> createState() => _ResetPasswordState();
}

class _ResetPasswordState extends State<ResetPassword> {
  final password = TextEditingController(),
      confirmation = TextEditingController();
  bool busy = false, completed = false;
  String? error;
  @override
  void dispose() {
    password.dispose();
    confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => AuthFrame(
    title: completed ? 'Password reset' : 'Reset Password',
    subtitle: completed
        ? 'Your password has been changed.'
        : 'Choose a new password for your account.',
    child: completed
        ? Column(
            children: [
              const Icon(
                Icons.check_circle_outline,
                size: 56,
                color: Colors.green,
              ),
              TextButton(
                onPressed: () => widget.go(AppPage.login),
                child: const Text('Go to Login'),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'New password',
                  helperText:
                      '8-50 characters, with lowercase, uppercase, and a digit',
                ),
              ),
              const SizedBox(height: 13),
              TextField(
                controller: confirmation,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirm password',
                ),
              ),
              if (error != null)
                Text(error!, style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (!RegExp(r'^(?=.*[a-z])(?=.*[A-Z])(?=.*\d).{8,50}$')
                            .hasMatch(password.text)) {
                          setState(
                            () => error = 'Password must be 8-50 characters and contain a lowercase letter, uppercase letter, and digit.',
                          );
                          return;
                        }
                        if (password.text != confirmation.text) {
                          setState(() => error = 'Passwords do not match.');
                          return;
                        }
                        setState(() {
                          busy = true;
                          error = null;
                        });
                        try {
                          await widget.api.resetPassword(
                            widget.token,
                            password.text,
                          );
                          if (mounted) setState(() => completed = true);
                        } catch (e) {
                          if (mounted)
                            setState(
                              () => error = e.toString().replaceFirst(
                                'Exception: ',
                                '',
                              ),
                            );
                        } finally {
                          if (mounted) setState(() => busy = false);
                        }
                      },
                child: Text(busy ? 'Saving…' : 'Reset Password'),
              ),
            ],
          ),
  );
}

class Register extends StatefulWidget {
  const Register({
    super.key,
    required this.api,
    required this.go,
    this.inviteToken,
  });
  final ApiClient api;
  final ValueChanged<AppPage> go;
  final String? inviteToken;
  @override
  State<Register> createState() => _RegisterState();
}

class _RegisterState extends State<Register> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController(),
      email = TextEditingController(),
      password = TextEditingController(),
      address = TextEditingController(),
      city = TextEditingController(),
      country = TextEditingController(),
      mobile = TextEditingController();
  bool busy = false;
  bool invitationLoading = false;
  bool invitationReady = false;
  String? error;
  bool submitted = false;

  @override
  void initState() {
    super.initState();
    if (widget.inviteToken?.isNotEmpty == true) {
      invitationLoading = true;
      _loadInvitationEmail(widget.inviteToken!);
    }
  }

  Future<void> _loadInvitationEmail(String token) async {
    try {
      final invitedEmail = await widget.api.operatorInvitationEmail(token);
      if (!mounted) return;
      email.text = invitedEmail;
      setState(() {
        invitationReady = invitedEmail.isNotEmpty;
        error = invitationReady
            ? null
            : 'The invitation link is invalid or expired.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        invitationReady = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => invitationLoading = false);
    }
  }

  @override
  void dispose() {
    for (final controller in [
      name,
      email,
      password,
      address,
      city,
      country,
      mobile,
    ])
      controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => AuthFrame(
    title: submitted ? 'Check your email' : 'Create your account',
    subtitle: submitted
        ? 'Your verification link has been sent. Activate your account before logging in.'
        : widget.inviteToken?.isNotEmpty == true
        ? 'Complete your operator invitation registration.'
        : 'New accounts start as Network Admin and Pending.',
    child: Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (submitted)
            const Icon(Icons.mark_email_read_outlined, size: 56, color: blue)
          else ...[
            TextFormField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Full name'),
              maxLength: 50,
              validator: (v) {
                final value = v?.trim() ?? '';
                if (value.isEmpty) return 'Required';
                if (value.length > 50 ||
                    !RegExp(r'^[A-Za-z0-9 ._-]+$').hasMatch(value))
                  return 'Use up to 50 letters, numbers, spaces, periods, underscores, or hyphens.';
                return null;
              },
            ),
            const SizedBox(height: 13),
            TextFormField(
              controller: email,
              readOnly: widget.inviteToken?.isNotEmpty == true,
              enabled:
                  widget.inviteToken?.isNotEmpty != true || invitationReady,
              decoration: InputDecoration(
                labelText: 'Email address',
                helperText: widget.inviteToken?.isNotEmpty == true
                    ? 'This email address is fixed by the invitation.'
                    : null,
              ),
              validator: (v) =>
                  RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v ?? '')
                  ? null
                  : 'Enter a valid email',
            ),
            const SizedBox(height: 13),
            TextFormField(
              controller: password,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password',
                helperText:
                    '8-50 characters, with lowercase, uppercase, and a digit',
              ),
              validator: (v) =>
                  RegExp(r'^(?=.*[a-z])(?=.*[A-Z])(?=.*\d).{8,50}$')
                      .hasMatch(v ?? '')
                  ? null
                  : 'Does not meet requirements',
            ),
            const SizedBox(height: 13),
            TextFormField(
              controller: address,
              decoration: const InputDecoration(
                labelText: 'Address (optional)',
              ),
            ),
            const SizedBox(height: 13),
            TextFormField(
              controller: city,
              decoration: const InputDecoration(labelText: 'City (optional)'),
            ),
            const SizedBox(height: 13),
            TextFormField(
              controller: country,
              decoration: const InputDecoration(
                labelText: 'Country (optional)',
              ),
            ),
            const SizedBox(height: 13),
            TextFormField(
              controller: mobile,
              decoration: const InputDecoration(
                labelText: 'Mobile number (optional)',
              ),
            ),
            const SizedBox(height: 20),
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.red)),
            FilledButton(
              onPressed:
                  busy ||
                      invitationLoading ||
                      (widget.inviteToken?.isNotEmpty == true &&
                          !invitationReady)
                  ? null
                  : () async {
                      if (!form.currentState!.validate()) return;
                      try {
                        setState(() => busy = true);
                        await widget.api.register({
                          'fullname': name.text.trim(),
                          'email': email.text.trim(),
                          'password': password.text,
                          'address': address.text.trim(),
                          'city': city.text.trim(),
                          'country': country.text.trim(),
                          'mobile_number': mobile.text.trim(),
                          if (widget.inviteToken?.isNotEmpty == true)
                            'invite_token': widget.inviteToken,
                        });
                        if (mounted) setState(() => submitted = true);
                      } catch (e) {
                        if (mounted)
                          setState(
                            () => error = e.toString().replaceFirst(
                              'Exception: ',
                              '',
                            ),
                          );
                      } finally {
                        if (mounted) setState(() => busy = false);
                      }
                    },
              child: Text(busy ? 'Registering…' : 'Register'),
            ),
            Align(
              alignment: Alignment.center,
              child: TextButton(
                onPressed: () => widget.go(AppPage.forgotPassword),
                child: const Text('Forgot Password?'),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class Dashboard extends StatefulWidget {
  const Dashboard({
    super.key,
    required this.user,
    required this.api,
    this.publicSlug,
  });
  final User user;
  final ApiClient api;
  final String? publicSlug;

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  List<DashboardItem> dashboards = [];
  List<PanelItem> activePanels = [];
  DashboardItem? selected;
  bool loading = true;
  String? error;
  Timer? refreshTimer;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    super.dispose();
  }

  void scheduleRefresh() {
    refreshTimer?.cancel();
    final interval = selected?.updateInterval ?? 180;
    if (selected == null || selected!.status.toLowerCase() != 'active') return;
    refreshTimer = Timer.periodic(
      Duration(seconds: interval),
      (_) => load(keepSelected: true),
    );
  }

  Future<void> load({bool keepSelected = false}) async {
    final selectedId = keepSelected ? selected?.id : null;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      if (widget.publicSlug != null) {
        final publicDashboard = await widget.api.publicDashboard(
          widget.publicSlug!,
        );
        if (mounted) {
          setState(() {
            dashboards = [publicDashboard];
            activePanels = const [];
            selected = publicDashboard;
          });
        }
        scheduleRefresh();
        return;
      }
      final results = await Future.wait([
        widget.api.dashboards(),
        widget.api.panels(),
      ]);
      final loadedDashboards = results[0] as List<DashboardItem>;
      final loadedPanels = (results[1] as List<PanelItem>)
          .where((panel) => panel.status.toLowerCase() == 'active')
          .toList();
      DashboardItem? chosen;
      for (final dashboard in loadedDashboards) {
        if (dashboard.status.toLowerCase() == 'active' && dashboard.isDefault) {
          chosen = dashboard;
          break;
        }
      }
      if (selectedId != null) {
        for (final dashboard in loadedDashboards) {
          if (dashboard.id == selectedId &&
              dashboard.status.toLowerCase() == 'active') {
            chosen = dashboard;
            break;
          }
        }
      }
      if (chosen == null) {
        for (final dashboard in loadedDashboards) {
          if (dashboard.status.toLowerCase() == 'active') {
            chosen = dashboard;
            break;
          }
        }
      }
      if (mounted)
        setState(() {
          dashboards = loadedDashboards;
          activePanels = loadedPanels;
          selected = chosen;
        });
      scheduleRefresh();
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> create([DashboardItem? item]) async {
    final name = TextEditingController(text: item?.name ?? '');
    final slug = TextEditingController(
      text: item?.slug ?? dashboardSlugFromName(item?.name ?? ''),
    );
    var slugManuallyEdited = item?.slug.isNotEmpty ?? false;
    final selectedPanels = <PanelItem>[];
    for (final dashboardPanel in item?.panels ?? <DashboardPanelItem>[]) {
      for (final panel in activePanels) {
        if (panel.id == dashboardPanel.id) selectedPanels.add(panel);
      }
    }
    var isDefault = item?.isDefault ?? false;
    var status = item?.status ?? 'active';
    final updateInterval = TextEditingController(
      text: '${item?.updateInterval ?? 180}',
    );
    var advanced = false;
    var hidePanelDescription = item?.hidePanelDescription ?? true;
    var showDatapointTimestamp = item?.showDatapointTimestamp ?? true;
    var showIndicators = item?.showIndicators ?? true;
    var showDatapointValue = item?.showDatapointValue ?? true;
    var showDatapointIndicatorRangeName =
        item?.showDatapointIndicatorRangeName ?? false;
    var isPublic = item?.isPublic ?? false;
    PanelItem? pending;
    String? formError;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final available = activePanels
              .where(
                (panel) => !selectedPanels.any((item) => item.id == panel.id),
              )
              .toList();
          return AlertDialog(
            title: Text(item == null ? 'Create Dashboard' : 'Edit Dashboard'),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: name,
                      autofocus: true,
                      maxLength: 100,
                      onChanged: (_) {
                        if (!slugManuallyEdited) {
                          slug.text = dashboardSlugFromName(name.text);
                          slug.selection = TextSelection.collapsed(
                            offset: slug.text.length,
                          );
                        }
                        setDialogState(() {});
                      },
                      decoration: const InputDecoration(labelText: 'Name *'),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Panels',
                      style: TextStyle(fontWeight: FontWeight.w700, color: ink),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            value: pending?.id,
                            hint: const Text('Select an active Panel'),
                            items: available
                                .map(
                                  (panel) => DropdownMenuItem(
                                    value: panel.id,
                                    child: Text(panel.name),
                                  ),
                                )
                                .toList(),
                            onChanged: (value) => setDialogState(
                              () => pending = value == null
                                  ? null
                                  : available.firstWhere(
                                      (panel) => panel.id == value,
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Add Panel',
                          onPressed: pending == null
                              ? null
                              : () => setDialogState(() {
                                  selectedPanels.add(pending!);
                                  pending = null;
                                }),
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                      ],
                    ),
                    if (selectedPanels.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'No panels selected.',
                          style: TextStyle(color: muted),
                        ),
                      ),
                    ...selectedPanels.asMap().entries.map(
                      (entry) => ListTile(
                        dense: true,
                        leading: CircleAvatar(
                          radius: 13,
                          child: Text('${entry.key + 1}'),
                        ),
                        title: Text(entry.value.name),
                        trailing: IconButton(
                          tooltip: 'Remove Panel',
                          onPressed: () => setDialogState(
                            () => selectedPanels.removeAt(entry.key),
                          ),
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Default'),
                      value: isDefault,
                      onChanged: (value) =>
                          setDialogState(() => isDefault = value),
                    ),
                    DropdownButtonFormField<String>(
                      value: status,
                      decoration: const InputDecoration(labelText: 'Status *'),
                      items: const [
                        DropdownMenuItem(
                          value: 'active',
                          child: Text('Active'),
                        ),
                        DropdownMenuItem(
                          value: 'inactive',
                          child: Text('Inactive'),
                        ),
                      ],
                      onChanged: (value) =>
                          setDialogState(() => status = value ?? 'active'),
                    ),
                    ExpansionTile(
                      title: const Text('Advanced'),
                      initiallyExpanded: advanced,
                      onExpansionChanged: (value) =>
                          setDialogState(() => advanced = value),
                      children: [
                        TextField(
                          controller: updateInterval,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Update Interval (seconds) *',
                          ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Hide Panel Description'),
                          value: hidePanelDescription,
                          onChanged: (value) => setDialogState(
                            () => hidePanelDescription = value,
                          ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Show Datapoint Timestamp'),
                          value: showDatapointTimestamp,
                          onChanged: (value) => setDialogState(
                            () => showDatapointTimestamp = value,
                          ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Show Indicators'),
                          value: showIndicators,
                          onChanged: (value) =>
                              setDialogState(() => showIndicators = value),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Show Datapoint Value'),
                          value: showDatapointValue,
                          onChanged: (value) =>
                              setDialogState(() => showDatapointValue = value),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Show Datapoint Indicator Range Name',
                          ),
                          value: showDatapointIndicatorRangeName,
                          onChanged: (value) => setDialogState(
                            () => showDatapointIndicatorRangeName = value,
                          ),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Public'),
                          value: isPublic,
                          onChanged: (value) =>
                              setDialogState(() => isPublic = value),
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: slug,
                                enabled: isPublic,
                                maxLength: 50,
                                onChanged: (_) => slugManuallyEdited = true,
                                decoration: const InputDecoration(
                                  labelText: 'Slug',
                                  helperText: 'Public URL slug',
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Show public URL',
                              onPressed: isPublic && slug.text.trim().isNotEmpty
                                  ? () => showDialog<void>(
                                      context: context,
                                      builder: (c) => AlertDialog(
                                        title: const Text(
                                          'Public Dashboard URL',
                                        ),
                                        content: SelectableText(
                                          publicDashboardUrl(slug.text.trim()),
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.pop(c),
                                            child: const Text('Close'),
                                          ),
                                        ],
                                      ),
                                    )
                                  : null,
                              icon: const Icon(Icons.visibility_outlined),
                            ),
                            IconButton(
                              tooltip: 'Copy public URL',
                              onPressed: isPublic && slug.text.trim().isNotEmpty
                                  ? () async {
                                      await Clipboard.setData(
                                        ClipboardData(
                                          text: publicDashboardUrl(
                                            slug.text.trim(),
                                          ),
                                        ),
                                      );
                                      if (context.mounted)
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Public dashboard URL copied.',
                                            ),
                                          ),
                                        );
                                    }
                                  : null,
                              icon: const Icon(Icons.content_copy_outlined),
                            ),
                          ],
                        ),
                      ],
                    ),
                    if (formError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          formError!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () async {
                  if (!RegExp(r'^[A-Za-z0-9 _()\-]{1,100}$')
                      .hasMatch(name.text.trim())) {
                    setDialogState(
                      () => formError = 'Enter a valid name using letters, numbers, spaces, underscore, dash, and parentheses.',
                    );
                    return;
                  }
                  if (isPublic &&
                      !RegExp(r'^[a-z0-9-]{1,50}$')
                          .hasMatch(slug.text.trim().toLowerCase())) {
                    setDialogState(
                      () => formError = 'Public Slug is required and may contain only letters, numbers, and hyphens.',
                    );
                    return;
                  }
                  final interval = int.tryParse(updateInterval.text.trim());
                  if (interval == null || interval < 60) {
                    setDialogState(
                      () => formError = 'Update Interval is required and must be at least 60 seconds.',
                    );
                    return;
                  }
                  try {
                    final data = {
                      'name': name.text.trim(),
                      'panel_ids': selectedPanels
                          .map((panel) => panel.id)
                          .toList(),
                      'is_default': isDefault,
                      'status': status,
                      'update_interval': interval,
                      'hide_panel_description': hidePanelDescription,
                      'show_datapoint_timestamp': showDatapointTimestamp,
                      'show_indicators': showIndicators,
                      'show_datapoint_value': showDatapointValue,
                      'show_datapoint_indicator_range_name':
                          showDatapointIndicatorRangeName,
                      'is_public': isPublic,
                      'slug': slug.text.trim().toLowerCase(),
                    };
                    if (item == null)
                      await widget.api.createDashboard(data);
                    else
                      await widget.api.updateDashboard(item.id, data);
                    if (dialogContext.mounted)
                      Navigator.pop(dialogContext, true);
                  } catch (e) {
                    setDialogState(
                      () => formError = e.toString().replaceFirst(
                        'Exception: ',
                        '',
                      ),
                    );
                  }
                },
                child: Text(item == null ? 'Create' : 'Save'),
              ),
            ],
          );
        },
      ),
    );
    name.dispose();
    slug.dispose();
    updateInterval.dispose();
    if (saved == true) load();
  }

  Future<void> removeSelected() async {
    final dashboard = selected;
    if (dashboard == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Dashboard?'),
        content: Text('This will permanently delete “${dashboard.name}”.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.api.deleteDashboard(dashboard.id);
      await load();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
    }
  }

  Color indicatorColor(String color) {
    switch (color.toLowerCase()) {
      case 'green':
        return const Color(0xff2e8b57);
      case 'red':
        return const Color(0xffc0392b);
      case 'yellow':
        return const Color(0xffd4a017);
      case 'orange':
        return const Color(0xffd97706);
      case 'blue':
        return const Color(0xff2878c8);
      case 'grey':
        return const Color(0xff64748b);
      case 'black':
        return const Color(0xff1f2937);
      case 'white':
        return const Color(0xff94a3b8);
      default:
        return muted;
    }
  }

  IconData indicatorIconData(String icon) {
    switch (icon.toLowerCase()) {
      case 'thumbsup':
        return Icons.thumb_up_rounded;
      case 'thumbsdown':
        return Icons.thumb_down_rounded;
      case 'fire':
        return Icons.local_fire_department_rounded;
      case 'rain':
        return Icons.water_drop_rounded;
      case 'sun':
        return Icons.wb_sunny_rounded;
      case 'happyface':
        return Icons.sentiment_very_satisfied_rounded;
      case 'sadface':
        return Icons.sentiment_very_dissatisfied_rounded;
      case 'normalface':
        return Icons.sentiment_neutral_rounded;
      default:
        return Icons.circle_outlined;
    }
  }

  Widget indicatorBadge(PanelDatapointItem slot) {
    if (slot.indicatorFlagColor.isNotEmpty) {
      return Container(
        width: 22,
        height: 18,
        decoration: BoxDecoration(
          color: indicatorColor(slot.indicatorFlagColor),
          borderRadius: BorderRadius.circular(4),
          boxShadow: const [
            BoxShadow(
              color: Color(0x22000000),
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: const Icon(Icons.flag_rounded, size: 12, color: Colors.white),
      );
    }
    if (slot.indicatorDotColor.isNotEmpty) {
      return SizedBox(
        width: 22,
        height: 18,
        child: Center(
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: indicatorColor(slot.indicatorDotColor),
              shape: BoxShape.circle,
              boxShadow: const [
                BoxShadow(
                  color: Color(0x22000000),
                  blurRadius: 2,
                  offset: Offset(0, 1),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (slot.indicatorIcon.isNotEmpty) {
      return SizedBox(
        width: 22,
        height: 18,
        child: Icon(
          indicatorIconData(slot.indicatorIcon),
          size: 18,
          color: ink,
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget notificationBadge(PanelDatapointItem slot) {
    final color = slot.indicatorFlagColor.isNotEmpty
        ? indicatorColor(slot.indicatorFlagColor)
        : slot.indicatorDotColor.isNotEmpty
        ? indicatorColor(slot.indicatorDotColor)
        : Colors.grey;
    return SizedBox(
      width: 18,
      height: 18,
      child: CustomPaint(painter: WarningTrianglePainter(background: color)),
    );
  }

  Future<void> showDatapointHistory(PanelDatapointItem slot) async {
    var period = 'hour';
    var loading = true;
    String? error;
    List<Map<String, dynamic>> points = [];

    try {
      points = await widget.api.datapointHistory(slot.datapointId, period);
      loading = false;
    } catch (e) {
      loading = false;
      error = e.toString().replaceFirst('Exception: ', '');
    }

    Future<void> loadPoints(void Function(void Function()) update) async {
      update(() {
        loading = true;
        error = null;
      });
      try {
        final result = await widget.api.datapointHistory(
          slot.datapointId,
          period,
        );
        update(() {
          points = result;
          loading = false;
        });
      } catch (e) {
        update(() {
          loading = false;
          error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final historyPoints = points
              .map((point) {
                final value = double.tryParse('${point['value']}');
                final time = DateTime.tryParse('${point['time']}');
                if (value == null || time == null) return null;
                return HistoryPoint(time: time, value: value);
              })
              .whereType<HistoryPoint>()
              .toList();
          return AlertDialog(
            title: Text('${slot.datapointName} History'),
            content: SizedBox(
              width: 700,
              height: 390,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<String>(
                    value: period,
                    decoration: const InputDecoration(labelText: 'Period'),
                    items: const [
                      DropdownMenuItem(value: 'hour', child: Text('Last Hour')),
                      DropdownMenuItem(
                        value: '24h',
                        child: Text('Last 24 hours'),
                      ),
                      DropdownMenuItem(value: '7d', child: Text('Last 7 days')),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      period = value;
                      loadPoints(setDialogState);
                    },
                  ),
                  const SizedBox(height: 20),
                  Expanded(
                    child: loading
                        ? const Center(child: CircularProgressIndicator())
                        : error != null
                        ? Center(
                            child: Text(
                              error!,
                              style: const TextStyle(color: Colors.red),
                            ),
                          )
                        : historyPoints.isEmpty
                        ? const Center(
                            child: Text(
                              'No numeric telemetry data is available for this period.',
                              style: TextStyle(color: muted),
                            ),
                          )
                        : Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xfff5f9fd),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xffd9e7f3),
                              ),
                            ),
                            child: CustomPaint(
                              painter: HistoryGraphPainter(historyPoints),
                            ),
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
  }

  Color panelNoteColor(String value) {
    if (value.trim().isEmpty) return const Color(0xfff5f9fd);
    return indicatorColor(value);
  }

  Widget panelCard(DashboardPanelItem panel) {
    final statistics = <String, int>{};
    for (final slot in panel.datapoints) {
      final rangeName = slot.indicatorRangeName.trim();
      if (rangeName.isNotEmpty) {
        statistics[rangeName] = (statistics[rangeName] ?? 0) + 1;
      }
    }
    final statisticEntries = statistics.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));

    Widget elementTile(PanelDatapointItem slot, double width, double height) {
      final isNote =
          slot.elementType.toLowerCase() == 'note' || slot.noteId != null;
      final label = slot.displayName.isEmpty
          ? (isNote ? 'Note' : slot.datapointName)
          : slot.displayName;
      final value = slot.currentValue.isEmpty ? '-' : slot.currentValue;
      final showRangeName =
          selected!.showDatapointIndicatorRangeName &&
          slot.indicatorRangeName.isNotEmpty;
      final showValue = selected!.showDatapointValue && slot.showValue;
      final showIndicator =
          selected!.showIndicators &&
          slot.showIndicators &&
          (slot.indicatorFlagColor.isNotEmpty ||
              slot.indicatorDotColor.isNotEmpty ||
              slot.indicatorIcon.isNotEmpty);
      return Container(
        width: width,
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: isNote
              ? panelNoteColor(slot.noteBackgroundColor)
              : const Color(0xfff5f9fd),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xffd9e7f3)),
        ),
        child: isNote
            ? Align(
                alignment: Alignment.topLeft,
                child: Text(slot.noteText, style: const TextStyle(color: ink)),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          label,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: ink,
                          ),
                        ),
                      ),
                      if (slot.showNotificationIcon &&
                          slot.notificationCount > 0 &&
                          !const {'offline', 'online'}.contains(
                            slot.lastIndicatorRangeName.trim().toLowerCase(),
                          ))
                        Padding(
                          padding: const EdgeInsets.only(left: 5),
                          child: notificationBadge(slot),
                        ),
                    ],
                  ),
                  if (showValue || showRangeName || showIndicator)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showIndicator)
                          Padding(
                            padding: const EdgeInsets.only(right: 7),
                            child: indicatorBadge(slot),
                          ),
                        if (showValue || showRangeName)
                          Flexible(
                            child: RichText(
                              text: TextSpan(
                                style: TextStyle(
                                  fontSize: 16,
                                  color:
                                      slot.deviceOperationalStatus
                                              .trim()
                                              .toLowerCase() ==
                                          'offline'
                                      ? Colors.grey.shade600
                                      : blue,
                                  fontWeight: FontWeight.w700,
                                ),
                                children: [
                                  if (showValue) TextSpan(text: value),
                                  if (showValue && slot.unit.isNotEmpty)
                                    const TextSpan(
                                      text: ' ',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: muted,
                                      ),
                                    ),
                                  if (showValue && slot.unit.isNotEmpty)
                                    TextSpan(
                                      text: slot.unit,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: muted,
                                      ),
                                    ),
                                  if (showRangeName && showValue)
                                    const TextSpan(text: ' · '),
                                  if (showRangeName)
                                    TextSpan(
                                      text: slot.indicatorRangeName,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        color: ink,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  if (selected!.showDatapointValue &&
                      slot.showValue &&
                      selected!.showDatapointTimestamp &&
                      slot.telemetryTimestamp.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${slot.deviceOperationalStatus.trim().toLowerCase() == 'offline' ? 'Last Seen: ' : ''}${formatLastSeen(slot.telemetryTimestamp)}',
                            style: const TextStyle(fontSize: 10, color: muted),
                          ),
                          if (slot.enableGraphHistory)
                            Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: InkWell(
                                onTap: () => showDatapointHistory(slot),
                                borderRadius: BorderRadius.circular(4),
                                child: const Padding(
                                  padding: EdgeInsets.all(2),
                                  child: Icon(
                                    Icons.show_chart_rounded,
                                    size: 16,
                                    color: blue,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
      );
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 18),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              panel.name,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            if (!selected!.hidePanelDescription && panel.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  panel.description,
                  style: const TextStyle(color: muted),
                ),
              ),
            const Divider(height: 24),
            if (panel.datapoints.isEmpty)
              const Text(
                'No elements assigned to this panel.',
                style: TextStyle(color: muted),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final cellWidth = constraints.maxWidth / panel.maxColumns;
                  const cellHeight = 88.0;
                  return SizedBox(
                    height: cellHeight * panel.maxRows,
                    child: Stack(
                      children: panel.datapoints.map((slot) {
                        final left = (slot.column - 1) * cellWidth + 5;
                        final top = (slot.row - 1) * cellHeight + 5;
                        final width = (cellWidth * slot.colspan - 10)
                            .clamp(40.0, double.infinity)
                            .toDouble();
                        final height = (cellHeight * slot.rowspan - 10)
                            .clamp(40.0, double.infinity)
                            .toDouble();
                        return Positioned(
                          left: left,
                          top: top,
                          width: width,
                          height: height,
                          child: elementTile(slot, width, height),
                        );
                      }).toList(),
                    ),
                  );
                },
              ),
            if (panel.showStatistics)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xfff5f9fd),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xffd9e7f3)),
                  ),
                  child: Text(
                    statisticEntries.isEmpty
                        ? 'No indicator ranges available.'
                        : statisticEntries
                              .map((entry) => '${entry.key} = ${entry.value}')
                              .join(', '),
                    style: const TextStyle(
                      color: ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Frame(
    title: 'Dashboard',
    subtitle: selected != null && selected!.panels.isNotEmpty
        ? null
        : 'Welcome back, ${widget.user.name}.',
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: widget.publicSlug != null
                      ? Text(
                          selected?.name ?? 'Public Dashboard',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        )
                      : DropdownButtonFormField<int>(
                          value: selected?.id,
                          decoration: const InputDecoration(
                            labelText: 'Dashboard',
                          ),
                          items: dashboards
                              .where(
                                (item) => item.status.toLowerCase() == 'active',
                              )
                              .map(
                                (item) => DropdownMenuItem(
                                  value: item.id,
                                  child: Text(item.name),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            if (value == null) return;
                            setState(
                              () => selected = dashboards.firstWhere(
                                (item) => item.id == value,
                              ),
                            );
                            scheduleRefresh();
                          },
                        ),
                ),
                if (widget.publicSlug == null) const SizedBox(width: 14),
                if (widget.publicSlug == null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      FilledButton.icon(
                        onPressed: create,
                        icon: const Icon(Icons.add),
                        label: const Text('Create'),
                      ),
                      if (selected != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Edit Dashboard',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => create(selected),
                                icon: const Icon(Icons.edit_outlined, size: 19),
                              ),
                              IconButton(
                                tooltip: 'Delete Dashboard',
                                visualDensity: VisualDensity.compact,
                                onPressed: removeSelected,
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 19,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
              ],
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(error!, style: const TextStyle(color: Colors.red)),
              ),
            const SizedBox(height: 20),
            if (loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(28),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (selected == null)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Text(
                  'No active dashboards yet. Create one to get started.',
                  style: TextStyle(color: muted, fontSize: 17),
                ),
              )
            else if (selected!.panels.isEmpty)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Text(
                  'This dashboard has no panels.',
                  style: TextStyle(color: muted, fontSize: 17),
                ),
              )
            else
              ...selected!.panels.map(panelCard),
          ],
        ),
      ),
    ),
  );
}

class AlertsPage extends StatefulWidget {
  const AlertsPage({super.key, required this.api});
  final ApiClient api;
  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  final search = TextEditingController();
  AlertPageData? data;
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({int page = 1}) async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.api.alerts(q: search.text.trim(), page: page);
      if (mounted) setState(() => data = result);
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> clearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear alerts?'),
        content: const Text(
          'This will permanently clear the notifications shown for your account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.api.clearAlerts();
      await load();
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Widget cell(String value, {double width = 150}) => SizedBox(
    width: width,
    child: Text(value.isEmpty ? '-' : value, overflow: TextOverflow.ellipsis),
  );

  Widget statusPill(String status) {
    final normalized = status.toLowerCase();
    final color = normalized == 'online'
        ? Colors.green
        : normalized == 'offline'
        ? Colors.red
        : muted;
    return Container(
      constraints: const BoxConstraints(minWidth: 42, minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget rangePill(AlertItem item) {
    final color = item.flagColor.isNotEmpty
        ? alertIndicatorColor(item.flagColor)
        : item.dotColor.isNotEmpty
        ? alertIndicatorColor(item.dotColor)
        : Colors.grey;
    return Container(
      constraints: const BoxConstraints(minWidth: 42, minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        item.rangeName.isEmpty ? '-' : item.rangeName,
        style: TextStyle(
          color: color.computeLuminance() > .55 ? Colors.black87 : Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = data;
    return Frame(
      title: 'Alerts',
      subtitle: 'Notifications sent by AlertCat.',
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: search,
                      onSubmitted: (_) => load(),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        labelText: 'Search device or datapoint',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: () => load(),
                    icon: const Icon(Icons.search),
                    label: const Text('Search'),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: clearAll,
                    icon: const Icon(Icons.delete_sweep_outlined),
                    label: const Text('Clear'),
                  ),
                ],
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              const SizedBox(height: 16),
              if (loading)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (current == null || current.items.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(28),
                  child: Text(
                    'No notifications found.',
                    style: TextStyle(color: muted),
                  ),
                )
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columns: const [
                      DataColumn(label: Text('Datetime')),
                      DataColumn(label: Text('Device Name')),
                      DataColumn(label: Text('Device Oper. Status')),
                      DataColumn(label: Text('Datapoint Name')),
                      DataColumn(label: Text('Datapoint Value')),
                      DataColumn(label: Text('Event Name')),
                      DataColumn(label: Text('Indicator Range Name')),
                      DataColumn(
                        label: Text('Notification Profile Contact Group Names'),
                      ),
                    ],
                    rows: current.items
                        .map(
                          (item) => DataRow(
                            cells: [
                              DataCell(cell(item.dateTime, width: 170)),
                              DataCell(cell(item.deviceName)),
                              DataCell(statusPill(item.deviceStatus)),
                              DataCell(cell(item.datapointName)),
                              DataCell(cell(item.value)),
                              DataCell(cell(item.eventName, width: 90)),
                              DataCell(rangePill(item)),
                              DataCell(cell(item.contactGroups, width: 260)),
                            ],
                          ),
                        )
                        .toList(),
                  ),
                ),
              if (current != null && current.totalPages > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        'Page ${current.page} of ${current.totalPages}  (${current.total} alerts)',
                        style: const TextStyle(color: muted),
                      ),
                      const SizedBox(width: 12),
                      IconButton(
                        onPressed: current.page > 1
                            ? () => load(page: current.page - 1)
                            : null,
                        icon: const Icon(Icons.chevron_left),
                      ),
                      IconButton(
                        onPressed: current.page < current.totalPages
                            ? () => load(page: current.page + 1)
                            : null,
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class BasicPage extends StatelessWidget {
  const BasicPage({super.key, required this.title, required this.text});
  final String title, text;
  @override
  Widget build(BuildContext c) => Frame(
    title: title,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(text, style: const TextStyle(color: muted, fontSize: 17)),
      ),
    ),
  );
}

class SystemsPage extends StatefulWidget {
  const SystemsPage({super.key, required this.api});
  final ApiClient api;

  @override
  State<SystemsPage> createState() => _SystemsPageState();
}

class _SystemsPageState extends State<SystemsPage> {
  bool enabled = true;
  bool loading = true;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final value = await widget.api.systemPublicDashboardSearchEnabled();
      if (!mounted) return;
      setState(() {
        enabled = value;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> save() async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.api.updatePublicDashboardSearchEnabled(enabled);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('System settings saved.')));
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Frame(
    title: 'Systems',
    subtitle: 'Configure AlertCat system settings.',
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Enable Public Dashboard Search'),
                    subtitle: const Text(
                      'Allow visitors to search active public dashboards from the main page.',
                    ),
                    value: enabled,
                    onChanged: (value) => setState(() => enabled = value),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        error!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: saving ? null : save,
                    icon: saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined),
                    label: const Text('Save'),
                  ),
                ],
              ),
      ),
    ),
  );
}

class PublicDashboardSearch extends StatefulWidget {
  const PublicDashboardSearch({
    super.key,
    required this.api,
    required this.onSelected,
  });
  final ApiClient api;
  final ValueChanged<String> onSelected;

  @override
  State<PublicDashboardSearch> createState() => _PublicDashboardSearchState();
}

class _PublicDashboardSearchState extends State<PublicDashboardSearch> {
  final controller = TextEditingController();
  final layerLink = LayerLink();
  Timer? debounce;
  OverlayEntry? overlayEntry;
  bool enabled = false;
  bool searching = false;
  List<PublicDashboardSearchResult> results = [];

  @override
  void initState() {
    super.initState();
    loadSetting();
  }

  @override
  void dispose() {
    debounce?.cancel();
    overlayEntry?.remove();
    controller.dispose();
    super.dispose();
  }

  void hideResults() {
    overlayEntry?.remove();
    overlayEntry = null;
  }

  void showResults() {
    if (!mounted || results.isEmpty) {
      hideResults();
      return;
    }
    if (overlayEntry == null) {
      overlayEntry = OverlayEntry(
        builder: (context) => Positioned(
          width: 320,
          child: CompositedTransformFollower(
            link: layerLink,
            showWhenUnlinked: false,
            offset: const Offset(0, 58),
            child: Material(
              elevation: 8,
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  children: results
                      .map(
                        (result) => ListTile(
                          dense: true,
                          title: Text(result.name),
                          onTap: () {
                            controller.clear();
                            setState(() => results = []);
                            hideResults();
                            widget.onSelected(result.slug);
                          },
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          ),
        ),
      );
      Overlay.of(context, rootOverlay: true).insert(overlayEntry!);
    } else {
      overlayEntry!.markNeedsBuild();
    }
  }

  Future<void> loadSetting() async {
    try {
      final value = await widget.api.publicDashboardSearchEnabled();
      if (mounted) setState(() => enabled = value);
    } catch (_) {}
  }

  void search(String value) {
    debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() => results = []);
      hideResults();
      return;
    }
    debounce = Timer(const Duration(milliseconds: 250), () async {
      if (!enabled) return;
      setState(() => searching = true);
      try {
        final found = await widget.api.searchPublicDashboards(value.trim());
        if (mounted) {
          setState(() => results = found);
          showResults();
        }
      } catch (_) {
        if (mounted) {
          setState(() => results = []);
          hideResults();
        }
      } finally {
        if (mounted) setState(() => searching = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!enabled) return const SizedBox.shrink();
    return SizedBox(
      width: 320,
      child: CompositedTransformTarget(
        link: layerLink,
        child: TextField(
          controller: controller,
          onChanged: search,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'Search public dashboards',
            hintStyle: const TextStyle(color: Color(0xffd9e9ff)),
            prefixIcon: const Icon(Icons.search, color: Colors.white),
            suffixIcon: searching
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
            filled: true,
            fillColor: const Color(0x22ffffff),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: const BorderSide(color: Color(0x99ffffff)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: const BorderSide(color: Color(0x99ffffff)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(24),
              borderSide: const BorderSide(color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

class Account extends StatelessWidget {
  const Account({super.key, required this.user});
  final User user;
  @override
  Widget build(BuildContext c) => Frame(
    title: 'Account',
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              user.name,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: ink,
              ),
            ),
            Text(user.email, style: const TextStyle(color: muted)),
            const Divider(height: 30),
            Text('Role: ${user.role.label}'),
            Text('Status: ${user.status}'),
          ],
        ),
      ),
    ),
  );
}

class UserManagement extends StatefulWidget {
  const UserManagement({
    super.key,
    required this.users,
    required this.api,
    required this.onChanged,
  });
  final List<User> users;
  final ApiClient api;
  final VoidCallback onChanged;
  @override
  State<UserManagement> createState() => _UsersState();
}

class DeviceManagement extends StatefulWidget {
  const DeviceManagement({super.key, required this.api});
  final ApiClient api;
  @override
  State<DeviceManagement> createState() => _DeviceManagementState();
}

class _DeviceManagementState extends State<DeviceManagement> {
  final search = TextEditingController();
  List<DeviceItem> items = [];
  List<DeviceProfileItem> profiles = [];
  bool loading = true;
  bool descending = false;
  String sort = 'name';
  String? error;

  @override
  void initState() {
    super.initState();
    load();
    loadProfiles();
  }

  Future<void> loadProfiles() async {
    try {
      final result = await widget.api.deviceProfiles(
        sort: 'created_at',
        descending: false,
      );
      if (mounted) setState(() => profiles = result);
    } catch (_) {}
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.api.devices(
        q: search.text.trim(),
        sort: sort,
        descending: descending,
      );
      if (mounted) setState(() => items = result);
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> edit([DeviceItem? item]) async {
    if (profiles.isEmpty) await loadProfiles();
    if (!mounted) return;
    if (profiles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add a Device Profile before adding a Device.'),
        ),
      );
      return;
    }
    final name = TextEditingController(text: item?.name ?? '');
    final description = TextEditingController(text: item?.description ?? '');
    final mac = TextEditingController(text: item?.macAddress ?? '');
    final devEui = TextEditingController(text: item?.devEui ?? '');
    final devAddr = TextEditingController(text: item?.devAddr ?? '');
    String type = item?.type ?? 'Sensor';
    String status = item?.status ?? 'Active';
    String operationalStatus = item?.operationalStatus ?? 'Unknown';
    bool enableManualTelemetry = item?.enableManualTelemetry ?? false;
    int selectedProfileId =
        item?.deviceProfileId != null &&
            profiles.any((profile) => profile.id == item!.deviceProfileId)
        ? item!.deviceProfileId!
        : profiles.first.id;
    bool advanced = false;
    String? formError;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('${item == null ? 'Add' : 'Edit'} Device'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    autofocus: true,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Name *',
                      helperText: 'Letters, numbers, spaces, dash, underscore, parentheses',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: type,
                    decoration: const InputDecoration(labelText: 'Type *'),
                    items:
                        const [
                              'Sensor',
                              'Controller',
                              'Gateway',
                              'Probe',
                              'Network Device',
                              'Others',
                            ]
                            .map(
                              (v) => DropdownMenuItem(value: v, child: Text(v)),
                            )
                            .toList(),
                    onChanged: (v) => setDialogState(() => type = v!),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: description,
                    maxLength: 200,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: status,
                    decoration: const InputDecoration(labelText: 'Status *'),
                    items: const ['Active', 'Inactive', 'Pending']
                        .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                        .toList(),
                    onChanged: (v) => setDialogState(() => status = v!),
                  ),
                  const SizedBox(height: 4),
                  DropdownButtonFormField<int>(
                    value: selectedProfileId,
                    decoration: const InputDecoration(
                      labelText: 'Device Profile *',
                    ),
                    items: profiles
                        .map(
                          (profile) => DropdownMenuItem<int>(
                            value: profile.id,
                            child: Text(profile.name),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => selectedProfileId = value);
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  ExpansionTile(
                    title: const Text('Advanced'),
                    initiallyExpanded: advanced,
                    onExpansionChanged: (v) =>
                        setDialogState(() => advanced = v),
                    children: [
                      TextField(
                        controller: mac,
                        decoration: const InputDecoration(
                          labelText: 'MAC Address',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: devEui,
                        decoration: const InputDecoration(labelText: 'DevEUI'),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: devAddr,
                        decoration: const InputDecoration(labelText: 'DevAddr'),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        value: operationalStatus,
                        decoration: const InputDecoration(
                          labelText: 'Operational Status',
                        ),
                        items: const ['Online', 'Offline', 'Unknown', 'Manual']
                            .map(
                              (v) => DropdownMenuItem(value: v, child: Text(v)),
                            )
                            .toList(),
                        onChanged: (v) =>
                            setDialogState(() => operationalStatus = v!),
                      ),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Enable Manual Telemetry'),
                        value: enableManualTelemetry,
                        onChanged: (value) =>
                            setDialogState(() => enableManualTelemetry = value),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                  if (formError != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formError!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  final value = name.text.trim();
                  if (!RegExp(r'^[A-Za-z0-9 _()\-]{1,100}$').hasMatch(value)) {
                    setDialogState(
                      () => formError = 'Enter a valid device name.',
                    );
                    return;
                  }
                  final data = {
                    'name': value,
                    'type': type,
                    'description': description.text.trim(),
                    'status': status,
                    'mac_address': mac.text.trim(),
                    'dev_eui': devEui.text.trim(),
                    'dev_addr': devAddr.text.trim(),
                    'device_profile_id': selectedProfileId,
                    'operational_status': operationalStatus,
                    'enable_manual_telemetry': enableManualTelemetry,
                  };
                  if (item == null)
                    await widget.api.createDevice(data);
                  else
                    await widget.api.updateDevice(item.id, data);
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (e) {
                  setDialogState(
                    () => formError = e.toString().replaceFirst(
                      'Exception: ',
                      '',
                    ),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    description.dispose();
    mac.dispose();
    devEui.dispose();
    devAddr.dispose();
    if (saved == true) load();
  }

  Future<void> remove(DeviceItem item) async {
    if (item.status != 'Inactive' && item.status != 'Pending') return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete device?'),
        content: Text('Delete “${item.name}”?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await widget.api.deleteDevice(item.id);
        load();
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.toString().replaceFirst('Exception: ', '')),
            ),
          );
      }
    }
  }

  String randomUuid() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int value) => value.toRadixString(16).padLeft(2, '0');
    final encoded = bytes.map(hex).join();
    return '${encoded.substring(0, 8)}-${encoded.substring(8, 12)}-${encoded.substring(12, 16)}-${encoded.substring(16, 20)}-${encoded.substring(20)}';
  }

  String randomGatewayId() {
    final random = Random.secure();
    return List<int>.generate(
      8,
      (_) => random.nextInt(256),
    ).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<void> addTelemetry(DeviceItem device) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final receivedAt = TextEditingController(text: now);
    final chirpstackTime = TextEditingController(text: now);
    final deduplicationId = TextEditingController(text: randomUuid());
    final fPort = TextEditingController(
      text: '${Random.secure().nextInt(223) + 1}',
    );
    final rawPayload = TextEditingController(
      text: base64Encode(
        List<int>.generate(8, (_) => Random.secure().nextInt(256)),
      ),
    );
    final decodedPayload = TextEditingController(
      text: '{"manual":true,"value":0}',
    );
    final gatewayId = TextEditingController(text: randomGatewayId());
    String? formError;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Add Telemetry — ${device.name}'),
          content: SizedBox(
            width: 700,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: receivedAt,
                    decoration: const InputDecoration(
                      labelText: 'Received At *',
                      helperText: 'ISO-8601 date and time',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: chirpstackTime,
                    decoration: const InputDecoration(
                      labelText: 'ChirpStack Time *',
                      helperText: 'ISO-8601 date and time',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: deduplicationId,
                    decoration: const InputDecoration(
                      labelText: 'Deduplication ID *',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: fPort,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'FPort *',
                      helperText: '1–223',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: rawPayload,
                    decoration: const InputDecoration(
                      labelText: 'Raw Payload *',
                      helperText: 'Base64 encoded payload',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: decodedPayload,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'Decoded Payload *',
                      helperText: 'Valid JSON object or array',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: gatewayId,
                    decoration: const InputDecoration(
                      labelText: 'Gateway ID *',
                      helperText: '16 hexadecimal characters',
                    ),
                  ),
                  if (formError != null) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formError!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  final port = int.tryParse(fPort.text.trim());
                  final raw = rawPayload.text.trim();
                  final decoded = jsonDecode(decodedPayload.text.trim());
                  if (port == null || port < 1 || port > 223)
                    throw const FormatException(
                      'FPort must be between 1 and 223.',
                    );
                  if (!RegExp(
                    r'^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[1-5][a-fA-F0-9]{3}-[89abAB][a-fA-F0-9]{3}-[a-fA-F0-9]{12}$',
                  ).hasMatch(deduplicationId.text.trim()))
                    throw const FormatException(
                      'Deduplication ID must be a valid UUID.',
                    );
                  if (base64Decode(raw).isEmpty)
                    throw const FormatException(
                      'Raw Payload must be valid Base64.',
                    );
                  if (decoded is! Map && decoded is! List)
                    throw const FormatException(
                      'Decoded Payload must be a JSON object or array.',
                    );
                  if (!RegExp(r'^[a-fA-F0-9]{16}$')
                      .hasMatch(gatewayId.text.trim()))
                    throw const FormatException(
                      'Gateway ID must be 16 hexadecimal characters.',
                    );
                  DateTime.parse(receivedAt.text.trim());
                  DateTime.parse(chirpstackTime.text.trim());
                  await widget.api.addManualTelemetry(device.id, {
                    'received_at': receivedAt.text.trim(),
                    'chirpstack_time': chirpstackTime.text.trim(),
                    'deduplication_id': deduplicationId.text.trim(),
                    'f_port': port,
                    'raw_payload': raw,
                    'decoded_payload_json': decodedPayload.text.trim(),
                    'gateway_id': gatewayId.text.trim(),
                  });
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (e) {
                  setDialogState(
                    () => formError = e is FormatException
                        ? e.message
                        : e.toString().replaceFirst('Exception: ', ''),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    receivedAt.dispose();
    chirpstackTime.dispose();
    deduplicationId.dispose();
    fPort.dispose();
    rawPayload.dispose();
    decodedPayload.dispose();
    gatewayId.dispose();
    if (saved == true) load();
  }

  Future<void> showLastTelemetry(DeviceItem device) async {
    try {
      final telemetry = await widget.api.lastDeviceTelemetry(device.id);
      if (!mounted || telemetry == null) return;
      final decoded = telemetry['decoded_payload_json'];
      final telemetryId = (telemetry['id'] as num?)?.toInt();
      final isManual =
          telemetry['is_manual'] == true ||
          telemetry['is_manual'] == 1 ||
          '${telemetry['is_manual']}' == '1';
      String value(dynamic value) =>
          value == null || '$value'.isEmpty ? '-' : '$value';
      final receivedAt = TextEditingController(
        text: value(telemetry['received_at']),
      );
      final chirpstackTime = TextEditingController(
        text: value(telemetry['chirpstack_time']),
      );
      final deduplicationId = TextEditingController(
        text: value(telemetry['deduplication_id']),
      );
      final fPort = TextEditingController(text: value(telemetry['f_port']));
      final rawPayload = TextEditingController(
        text: value(telemetry['raw_payload']),
      );
      final decodedPayload = TextEditingController(
        text: decoded is String
            ? decoded
            : const JsonEncoder.withIndent('  ').convert(decoded ?? {}),
      );
      final gatewayId = TextEditingController(
        text: value(telemetry['gateway_id']),
      );
      String? formError;
      final deleted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text('Last Telemetry — ${device.name}'),
            content: SizedBox(
              width: 700,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isManual) ...[
                      TextField(
                        controller: receivedAt,
                        decoration: const InputDecoration(
                          labelText: 'Received At *',
                          helperText: 'ISO-8601 date and time',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: chirpstackTime,
                        decoration: const InputDecoration(
                          labelText: 'ChirpStack Time *',
                          helperText: 'ISO-8601 date and time',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: deduplicationId,
                        decoration: const InputDecoration(
                          labelText: 'Deduplication ID *',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: fPort,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'FPort *',
                          helperText: '1–223',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: rawPayload,
                        decoration: const InputDecoration(
                          labelText: 'Raw Payload *',
                          helperText: 'Base64 encoded payload',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: decodedPayload,
                        maxLines: 5,
                        decoration: const InputDecoration(
                          labelText: 'Decoded Payload *',
                          helperText: 'Valid JSON object or array',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: gatewayId,
                        decoration: const InputDecoration(
                          labelText: 'Gateway ID *',
                          helperText: '16 hexadecimal characters',
                        ),
                      ),
                    ] else ...[
                      telemetryField('Received At', receivedAt.text),
                      telemetryField('ChirpStack Time', chirpstackTime.text),
                      telemetryField('Deduplication ID', deduplicationId.text),
                      telemetryField('FPort', fPort.text),
                      telemetryField(
                        'Raw Payload',
                        rawPayload.text,
                        monospace: true,
                      ),
                      telemetryField(
                        'Decoded Payload',
                        decodedPayload.text,
                        monospace: true,
                      ),
                      telemetryField('Gateway ID', gatewayId.text),
                    ],
                    if (formError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        formError!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              if (isManual && telemetryId != null)
                FilledButton.icon(
                  icon: const Icon(Icons.save_outlined),
                  label: const Text('Save'),
                  onPressed: () async {
                    try {
                      final port = int.tryParse(fPort.text.trim());
                      final raw = rawPayload.text.trim();
                      final decodedValue = jsonDecode(
                        decodedPayload.text.trim(),
                      );
                      if (port == null || port < 1 || port > 223)
                        throw const FormatException(
                          'FPort must be between 1 and 223.',
                        );
                      if (!RegExp(
                        r'^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[1-5][a-fA-F0-9]{3}-[89abAB][a-fA-F0-9]{3}-[a-fA-F0-9]{12}$',
                      ).hasMatch(deduplicationId.text.trim()))
                        throw const FormatException(
                          'Deduplication ID must be a valid UUID.',
                        );
                      if (base64Decode(raw).isEmpty)
                        throw const FormatException(
                          'Raw Payload must be valid Base64.',
                        );
                      if (decodedValue is! Map && decodedValue is! List)
                        throw const FormatException(
                          'Decoded Payload must be a JSON object or array.',
                        );
                      if (!RegExp(r'^[a-fA-F0-9]{16}$')
                          .hasMatch(gatewayId.text.trim()))
                        throw const FormatException(
                          'Gateway ID must be 16 hexadecimal characters.',
                        );
                      DateTime.parse(receivedAt.text.trim());
                      DateTime.parse(chirpstackTime.text.trim());
                      await widget.api.updateManualTelemetry(
                        device.id,
                        telemetryId,
                        {
                          'received_at': receivedAt.text.trim(),
                          'chirpstack_time': chirpstackTime.text.trim(),
                          'deduplication_id': deduplicationId.text.trim(),
                          'f_port': port,
                          'raw_payload': raw,
                          'decoded_payload_json': decodedPayload.text.trim(),
                          'gateway_id': gatewayId.text.trim(),
                        },
                      );
                      if (dialogContext.mounted)
                        Navigator.pop(dialogContext, true);
                    } catch (e) {
                      setDialogState(
                        () => formError = e is FormatException
                            ? e.message
                            : e.toString().replaceFirst('Exception: ', ''),
                      );
                    }
                  },
                ),
              if (isManual && telemetryId != null)
                IconButton(
                  tooltip: 'Delete manually added telemetry',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final confirmed = await showDialog<bool>(
                      context: dialogContext,
                      builder: (confirmContext) => AlertDialog(
                        title: const Text('Delete telemetry?'),
                        content: const Text(
                          'Delete this manually added telemetry record?',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () =>
                                Navigator.pop(confirmContext, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton.tonal(
                            onPressed: () =>
                                Navigator.pop(confirmContext, true),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true) {
                      await widget.api.deleteDeviceTelemetry(
                        device.id,
                        telemetryId,
                      );
                      if (dialogContext.mounted)
                        Navigator.pop(dialogContext, true);
                    }
                  },
                ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      );
      receivedAt.dispose();
      chirpstackTime.dispose();
      deduplicationId.dispose();
      fPort.dispose();
      rawPayload.dispose();
      decodedPayload.dispose();
      gatewayId.dispose();
      if (deleted == true) load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  Widget telemetryField(String label, String value, {bool monospace = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700, color: ink),
            ),
            const SizedBox(height: 3),
            SelectableText(
              value,
              style: TextStyle(fontFamily: monospace ? 'monospace' : null),
            ),
          ],
        ),
      );

  void changeSort(String field) {
    setState(() {
      if (sort == field)
        descending = !descending;
      else {
        sort = field;
        descending = false;
      }
    });
    load();
  }

  @override
  Widget build(BuildContext context) => Frame(
    title: 'Devices',
    subtitle: 'Manage your devices and operational status.',
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: search,
                    onSubmitted: (_) => load(),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.devices_other_outlined),
                      labelText: 'Search devices',
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                FilledButton.icon(
                  onPressed: () => edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Device'),
                ),
              ],
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            if (loading)
              const Padding(
                padding: EdgeInsets.all(28),
                child: CircularProgressIndicator(),
              )
            else if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Text(
                  'No devices found.',
                  style: TextStyle(color: muted),
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  sortColumnIndex: {
                    'name': 1,
                    'type': 2,
                    'status': 3,
                    'operational_status': 4,
                  }[sort],
                  sortAscending: !descending,
                  columns: [
                    const DataColumn(label: Text('#')),
                    DataColumn(
                      label: const Text('Name'),
                      onSort: (_, __) => changeSort('name'),
                    ),
                    DataColumn(
                      label: const Text('Type'),
                      onSort: (_, __) => changeSort('type'),
                    ),
                    DataColumn(
                      label: const Text('Status'),
                      onSort: (_, __) => changeSort('status'),
                    ),
                    DataColumn(
                      label: const Text('Oper. Status'),
                      onSort: (_, __) => changeSort('operational_status'),
                    ),
                    const DataColumn(label: Text('DevEUI')),
                    const DataColumn(label: Text('Last Seen')),
                    const DataColumn(label: Text('Actions')),
                  ],
                  rows: items.asMap().entries.map((entry) {
                    final device = entry.value;
                    return DataRow(
                      cells: [
                        DataCell(Text('${entry.key + 1}')),
                        DataCell(
                          Text(
                            device.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        DataCell(Text(device.type)),
                        DataCell(Text(device.status)),
                        DataCell(
                          operationalStatusCell(device.operationalStatus),
                        ),
                        DataCell(
                          Text(device.devEui.isEmpty ? '-' : device.devEui),
                        ),
                        DataCell(Text(formatLastSeen(device.lastSeen))),
                        DataCell(
                          Row(
                            children: [
                              if (device.enableManualTelemetry)
                                IconButton(
                                  tooltip: 'Add Telemetry',
                                  onPressed: () => addTelemetry(device),
                                  icon: const Icon(Icons.add_chart_outlined),
                                ),
                              if (device.hasTelemetry ||
                                  device.lastSeen.isNotEmpty)
                                IconButton(
                                  tooltip: 'View Last Telemetry',
                                  onPressed: () => showLastTelemetry(device),
                                  icon: const Icon(Icons.receipt_long_outlined),
                                ),
                              IconButton(
                                tooltip: 'Edit',
                                onPressed: () => edit(device),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              if (device.status == 'Inactive' ||
                                  device.status == 'Pending')
                                IconButton(
                                  tooltip: 'Delete',
                                  onPressed: () => remove(device),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class DeviceProfilesPage extends StatefulWidget {
  const DeviceProfilesPage({super.key, required this.api});
  final ApiClient api;

  @override
  State<DeviceProfilesPage> createState() => _DeviceProfilesPageState();
}

class _DeviceProfilesPageState extends State<DeviceProfilesPage> {
  final search = TextEditingController();
  List<DeviceProfileItem> items = [];
  bool loading = true;
  bool descending = false;
  String sort = 'name';
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.api.deviceProfiles(
        q: search.text.trim(),
        sort: sort,
        descending: descending,
      );
      if (mounted) setState(() => items = result);
    } catch (e) {
      if (mounted) {
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> edit([DeviceProfileItem? item]) async {
    final name = TextEditingController(text: item?.name ?? '');
    final description = TextEditingController(text: item?.description ?? '');
    final retention = TextEditingController(
      text: '${item?.telemetryRetentionPeriod ?? 7}',
    );
    final maxTime = TextEditingController(
      text: '${item?.operationalStatusChangeMaxTime ?? 30}',
    );
    String? formError;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('${item == null ? 'Add' : 'Edit'} Device Profile'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    autofocus: true,
                    maxLength: 160,
                    decoration: const InputDecoration(labelText: 'Name *'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: description,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: retention,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Telemetry Retention Period (days) *',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: maxTime,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Oper Status Change Max Time (minutes) *',
                    ),
                  ),
                  if (formError != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          formError!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final profileName = name.text.trim();
                final retentionDays = int.tryParse(retention.text.trim());
                final statusMaxMinutes = int.tryParse(maxTime.text.trim());
                if (profileName.isEmpty ||
                    retentionDays == null ||
                    retentionDays < 1 ||
                    statusMaxMinutes == null ||
                    statusMaxMinutes < 1) {
                  setDialogState(
                    () => formError =
                        'Enter a name and positive whole-number values.',
                  );
                  return;
                }
                try {
                  final data = {
                    'name': profileName,
                    'description': description.text.trim(),
                    'telemetry_retention_period': retentionDays,
                    'operational_status_change_max_time': statusMaxMinutes,
                  };
                  if (item == null) {
                    await widget.api.createDeviceProfile(data);
                  } else {
                    await widget.api.updateDeviceProfile(item.id, data);
                  }
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext, true);
                  }
                } catch (e) {
                  setDialogState(
                    () => formError = e.toString().replaceFirst(
                      'Exception: ',
                      '',
                    ),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    description.dispose();
    retention.dispose();
    maxTime.dispose();
    if (saved == true) load();
  }

  Future<void> remove(DeviceProfileItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Device Profile?'),
        content: Text('This will permanently delete “${item.name}”.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await widget.api.deleteDeviceProfile(item.id);
        load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.toString().replaceFirst('Exception: ', '')),
            ),
          );
        }
      }
    }
  }

  void changeSort(String field) {
    setState(() {
      if (sort == field) {
        descending = !descending;
      } else {
        sort = field;
        descending = false;
      }
    });
    load();
  }

  @override
  Widget build(BuildContext context) => Frame(
    title: 'Device Profiles',
    subtitle: 'Manage telemetry retention and operational status settings.',
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: search,
                    onSubmitted: (_) => load(),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.tune_outlined),
                      labelText: 'Search device profiles',
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                FilledButton.icon(
                  onPressed: () => edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Profile'),
                ),
              ],
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            if (loading)
              const Padding(
                padding: EdgeInsets.all(28),
                child: CircularProgressIndicator(),
              )
            else if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Text('No device profiles found.'),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  sortColumnIndex: {
                    'name': 1,
                    'description': 2,
                    'telemetry_retention_period': 3,
                    'operational_status_change_max_time': 4,
                  }[sort],
                  sortAscending: !descending,
                  columns: [
                    const DataColumn(label: Text('#')),
                    DataColumn(
                      label: const Text('Name'),
                      onSort: (_, __) => changeSort('name'),
                    ),
                    DataColumn(
                      label: const Text('Description'),
                      onSort: (_, __) => changeSort('description'),
                    ),
                    DataColumn(
                      label: const Text('Telemetry Retention (days)'),
                      onSort: (_, __) =>
                          changeSort('telemetry_retention_period'),
                    ),
                    DataColumn(
                      label: const Text('Oper Status Max (minutes)'),
                      onSort: (_, __) =>
                          changeSort('operational_status_change_max_time'),
                    ),
                    const DataColumn(label: Text('Actions')),
                  ],
                  rows: items.asMap().entries.map((entry) {
                    final profile = entry.value;
                    return DataRow(
                      cells: [
                        DataCell(Text('${entry.key + 1}')),
                        DataCell(
                          Text(
                            profile.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        DataCell(
                          SizedBox(
                            width: 260,
                            child: Text(profile.description),
                          ),
                        ),
                        DataCell(Text('${profile.telemetryRetentionPeriod}')),
                        DataCell(
                          Text('${profile.operationalStatusChangeMaxTime}'),
                        ),
                        DataCell(
                          Row(
                            children: [
                              IconButton(
                                tooltip: 'Edit',
                                onPressed: () => edit(profile),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Delete',
                                onPressed: () => remove(profile),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class DatapointsPage extends StatefulWidget {
  const DatapointsPage({super.key, required this.api});
  final ApiClient api;

  @override
  State<DatapointsPage> createState() => _DatapointsPageState();
}

class _DatapointsPageState extends State<DatapointsPage> {
  final search = TextEditingController();
  List<DatapointItem> items = [];
  bool loading = true;
  bool descending = false;
  String sort = 'name';
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.api.datapoints(
        q: search.text.trim(),
        sort: sort,
        descending: descending,
      );
      if (mounted) setState(() => items = result);
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<List<DeviceItem>> activeDevices() async {
    final devices = await widget.api.devices();
    return devices.where((device) => device.status == 'Active').toList();
  }

  Future<void> edit([DatapointItem? item]) async {
    final devices = await activeDevices();
    final indicators = await widget.api.indicators();
    final notificationProfiles = (await widget.api.notificationProfiles())
        .where((profile) => profile.status == 'active')
        .toList();
    if (!mounted) return;
    if (devices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add an active device before creating a Datapoint.'),
        ),
      );
      return;
    }
    var selectedDeviceId = item?.deviceId;
    if (selectedDeviceId == null ||
        !devices.any((device) => device.id == selectedDeviceId))
      selectedDeviceId = devices.first.id;
    var keys = <String>[];
    try {
      keys = await widget.api.telemetryKeys(selectedDeviceId!);
    } catch (_) {}
    var selectedKey = item?.telemetryKey;
    if (selectedKey == null || !keys.contains(selectedKey))
      selectedKey = keys.isNotEmpty ? keys.first : null;
    var status = item?.status ?? 'active';
    int? selectedIndicatorId = item?.indicatorProfileId;
    if (selectedIndicatorId != null &&
        !indicators.any((indicator) => indicator.id == selectedIndicatorId))
      selectedIndicatorId = null;
    int? selectedNotificationProfileId = item?.notificationProfileId;
    if (selectedNotificationProfileId != null &&
        !notificationProfiles.any(
          (profile) => profile.id == selectedNotificationProfileId,
        ))
      selectedNotificationProfileId = null;
    var indicator = item?.enableIndicator ?? false;
    var alert = item?.enableAlert ?? false;
    var showNotificationIcon = item?.showNotificationIcon ?? false;
    var enableGraphHistory = item?.enableGraphHistory ?? false;
    var advanced = false;
    String? formError;
    final name = TextEditingController(text: item?.name ?? '');
    final description = TextEditingController(text: item?.description ?? '');
    final unit = TextEditingController(text: item?.unit ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('${item == null ? 'Add' : 'Edit'} Datapoint'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    autofocus: true,
                    maxLength: 100,
                    decoration: const InputDecoration(labelText: 'Name *'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: description,
                    maxLength: 200,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description *',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    value: selectedDeviceId,
                    decoration: const InputDecoration(labelText: 'Device *'),
                    items: devices
                        .map(
                          (device) => DropdownMenuItem(
                            value: device.id,
                            child: Text(device.name),
                          ),
                        )
                        .toList(),
                    onChanged: (value) async {
                      if (value == null) return;
                      setDialogState(() {
                        selectedDeviceId = value;
                        keys = [];
                        selectedKey = null;
                      });
                      try {
                        final loaded = await widget.api.telemetryKeys(value);
                        if (dialogContext.mounted)
                          setDialogState(() {
                            keys = loaded;
                            selectedKey = loaded.isNotEmpty
                                ? loaded.first
                                : null;
                          });
                      } catch (e) {
                        if (dialogContext.mounted)
                          setDialogState(
                            () => formError = e.toString().replaceFirst(
                              'Exception: ',
                              '',
                            ),
                          );
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: selectedKey,
                    decoration: const InputDecoration(
                      labelText: 'Telemetry Key *',
                    ),
                    hint: const Text('No telemetry keys available'),
                    items: keys
                        .map(
                          (key) =>
                              DropdownMenuItem(value: key, child: Text(key)),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setDialogState(() => selectedKey = value),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: status,
                    decoration: const InputDecoration(labelText: 'Status *'),
                    items: const ['active', 'inactive']
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setDialogState(() => status = value!),
                  ),
                  ExpansionTile(
                    title: const Text('Advanced'),
                    initiallyExpanded: advanced,
                    onExpansionChanged: (value) =>
                        setDialogState(() => advanced = value),
                    children: [
                      TextField(
                        controller: unit,
                        maxLength: 50,
                        decoration: const InputDecoration(labelText: 'Unit'),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<int?>(
                        value: selectedIndicatorId,
                        decoration: const InputDecoration(
                          labelText: 'Indicator Profile',
                        ),
                        items: [
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('None'),
                          ),
                          ...indicators.map(
                            (indicator) => DropdownMenuItem<int?>(
                              value: indicator.id,
                              child: Text(indicator.name),
                            ),
                          ),
                        ],
                        onChanged: (value) =>
                            setDialogState(() => selectedIndicatorId = value),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<int?>(
                        value: selectedNotificationProfileId,
                        decoration: const InputDecoration(
                          labelText: 'Notification Profile',
                        ),
                        items: [
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('None'),
                          ),
                          ...notificationProfiles.map(
                            (profile) => DropdownMenuItem<int?>(
                              value: profile.id,
                              child: Text(profile.name),
                            ),
                          ),
                        ],
                        onChanged: (value) => setDialogState(
                          () => selectedNotificationProfileId = value,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SwitchListTile(
                        title: const Text('Enable Indicator'),
                        value: indicator,
                        onChanged: (value) =>
                            setDialogState(() => indicator = value),
                      ),
                      SwitchListTile(
                        title: const Text('Enable Notification'),
                        value: alert,
                        onChanged: (value) =>
                            setDialogState(() => alert = value),
                      ),
                      SwitchListTile(
                        title: const Text('Show Notification Icon'),
                        value: showNotificationIcon,
                        onChanged: (value) =>
                            setDialogState(() => showNotificationIcon = value),
                      ),
                      SwitchListTile(
                        title: const Text('Enable Graph History'),
                        value: enableGraphHistory,
                        onChanged: (value) =>
                            setDialogState(() => enableGraphHistory = value),
                      ),
                    ],
                  ),
                  if (formError != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formError!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final validName = RegExp(r'^[A-Za-z0-9 _()\-]{1,100}$')
                    .hasMatch(name.text.trim());
                final validDescription = RegExp(
                  r'^[A-Za-z0-9 _()\-.,:;]{1,200}$',
                ).hasMatch(description.text.trim());
                if (!validName ||
                    !validDescription ||
                    selectedDeviceId == null ||
                    selectedKey == null) {
                  setDialogState(
                    () => formError = 'Enter valid required fields and select a telemetry key.',
                  );
                  return;
                }
                try {
                  final data = {
                    'name': name.text.trim(),
                    'description': description.text.trim(),
                    'device_id': selectedDeviceId,
                    'telemetry_key': selectedKey,
                    'unit': unit.text.trim(),
                    'indicator_id': selectedIndicatorId,
                    'notification_profile_id': selectedNotificationProfileId,
                    'status': status,
                    'enable_indicator': indicator,
                    'enable_alert': alert,
                    'show_notification_icon': showNotificationIcon,
                    'enable_graph_history': enableGraphHistory,
                  };
                  if (item == null)
                    await widget.api.createDatapoint(data);
                  else
                    await widget.api.updateDatapoint(item.id, data);
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (e) {
                  setDialogState(
                    () => formError = e.toString().replaceFirst(
                      'Exception: ',
                      '',
                    ),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    description.dispose();
    unit.dispose();
    if (saved == true) load();
  }

  Future<void> remove(DatapointItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Datapoint?'),
        content: Text('This will permanently delete “${item.name}”.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await widget.api.deleteDatapoint(item.id);
        load();
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.toString().replaceFirst('Exception: ', '')),
            ),
          );
      }
    }
  }

  void changeSort(String field) {
    setState(() {
      if (sort == field)
        descending = !descending;
      else {
        sort = field;
        descending = false;
      }
    });
    load();
  }

  @override
  Widget build(BuildContext context) => Frame(
    title: 'Datapoints',
    subtitle: 'Monitor selected telemetry values from active devices.',
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: search,
                    onSubmitted: (_) => load(),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.monitor_heart_outlined),
                      labelText: 'Search datapoints',
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                FilledButton.icon(
                  onPressed: () => edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Datapoint'),
                ),
              ],
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            if (loading)
              const Padding(
                padding: EdgeInsets.all(28),
                child: CircularProgressIndicator(),
              )
            else if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Text('No datapoints found.'),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  sortColumnIndex: {
                    'name': 1,
                    'description': 2,
                    'device': 3,
                    'telemetry_key': 4,
                    'status': 5,
                  }[sort],
                  sortAscending: !descending,
                  columns: [
                    const DataColumn(label: Text('#')),
                    DataColumn(
                      label: const Text('Name'),
                      onSort: (_, __) => changeSort('name'),
                    ),
                    DataColumn(
                      label: const Text('Description'),
                      onSort: (_, __) => changeSort('description'),
                    ),
                    DataColumn(
                      label: const Text('Device'),
                      onSort: (_, __) => changeSort('device'),
                    ),
                    DataColumn(
                      label: const Text('Telemetry Key'),
                      onSort: (_, __) => changeSort('telemetry_key'),
                    ),
                    DataColumn(
                      label: const Text('Status'),
                      onSort: (_, __) => changeSort('status'),
                    ),
                    const DataColumn(label: Text('Actions')),
                  ],
                  rows: items.asMap().entries.map((entry) {
                    final item = entry.value;
                    return DataRow(
                      cells: [
                        DataCell(Text('${entry.key + 1}')),
                        DataCell(
                          Text(
                            item.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        DataCell(
                          SizedBox(width: 260, child: Text(item.description)),
                        ),
                        DataCell(Text(item.deviceName)),
                        DataCell(Text(item.telemetryKey)),
                        DataCell(Text(item.status)),
                        DataCell(
                          Row(
                            children: [
                              IconButton(
                                tooltip: 'Edit',
                                onPressed: () => edit(item),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Delete',
                                onPressed: () => remove(item),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class PanelsPage extends StatefulWidget {
  const PanelsPage({super.key, required this.api});
  final ApiClient api;

  @override
  State<PanelsPage> createState() => _PanelsPageState();
}

class _PanelsPageState extends State<PanelsPage> {
  final search = TextEditingController();
  List<PanelItem> items = [];
  bool loading = true;
  bool descending = false;
  String sort = 'name';
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.api.panels(
        q: search.text.trim(),
        sort: sort,
        descending: descending,
      );
      if (mounted) setState(() => items = result);
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> edit([PanelItem? item]) async {
    final name = TextEditingController(text: item?.name ?? '');
    final description = TextEditingController(text: item?.description ?? '');
    final rows = TextEditingController(text: '${item?.maxRows ?? 1}');
    final columns = TextEditingController(text: '${item?.maxColumns ?? 1}');
    var status = item?.status ?? 'Active';
    var showStatistics = item?.showStatistics ?? false;
    String? formError;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('${item == null ? 'Add' : 'Edit'} Panel'),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    autofocus: true,
                    maxLength: 100,
                    decoration: const InputDecoration(labelText: 'Name *'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: description,
                    maxLength: 200,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: status,
                    decoration: const InputDecoration(labelText: 'Status *'),
                    items: const ['Active', 'Inactive']
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setDialogState(() => status = value!),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: rows,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Max Rows *'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: columns,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Max Columns *',
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Show Statistics'),
                    value: showStatistics,
                    onChanged: (value) =>
                        setDialogState(() => showStatistics = value),
                  ),
                  if (formError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formError!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final validName = RegExp(r'^[A-Za-z0-9 _()\-]{1,100}$')
                    .hasMatch(name.text.trim());
                final maxRows = int.tryParse(rows.text.trim());
                final maxColumns = int.tryParse(columns.text.trim());
                if (!validName ||
                    maxRows == null ||
                    maxRows < 1 ||
                    maxColumns == null ||
                    maxColumns < 1) {
                  setDialogState(
                    () => formError =
                        'Enter a valid name and positive row/column values.',
                  );
                  return;
                }
                try {
                  final data = {
                    'name': name.text.trim(),
                    'description': description.text.trim(),
                    'status': status,
                    'max_rows': maxRows,
                    'max_columns': maxColumns,
                    'show_statistics': showStatistics,
                  };
                  if (item == null)
                    await widget.api.createPanel(data);
                  else
                    await widget.api.updatePanel(item.id, data);
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (e) {
                  setDialogState(
                    () => formError = e.toString().replaceFirst(
                      'Exception: ',
                      '',
                    ),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    description.dispose();
    rows.dispose();
    columns.dispose();
    if (saved == true) load();
  }

  Future<void> remove(PanelItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Panel?'),
        content: Text('This will permanently delete “${item.name}”.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await widget.api.deletePanel(item.id);
        load();
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.toString().replaceFirst('Exception: ', '')),
            ),
          );
      }
    }
  }

  void changeSort(String field) {
    setState(() {
      if (sort == field)
        descending = !descending;
      else {
        sort = field;
        descending = false;
      }
    });
    load();
  }

  Future<void> openDatapoints(PanelItem panel) async {
    try {
      final slots = await widget.api.panelDatapoints(panel.id);
      final datapoints = (await widget.api.datapoints())
          .where((item) => item.status.toLowerCase() == 'active')
          .toList();
      final notes = await widget.api.notes();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            PanelDatapointItem? slotAt(int row, int column) {
              for (final slot in slots) {
                if (slot.row == row && slot.column == column) return slot;
              }
              return null;
            }

            Future<void> setTile(
              int row,
              int column, [
              PanelDatapointItem? existing,
            ]) async {
              if (datapoints.isEmpty && notes.isEmpty) {
                ScaffoldMessenger.of(this.context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Add an active Datapoint or Note before assigning one to a panel.',
                    ),
                  ),
                );
                return;
              }
              var noteMode = existing?.noteId != null;
              var selectedNoteId = existing?.noteId;
              var selectedId = existing?.datapointId;
              if (!noteMode &&
                  (selectedId == null ||
                      !datapoints.any((item) => item.id == selectedId))) {
                selectedId = datapoints.isEmpty ? null : datapoints.first.id;
              }
              if (noteMode &&
                  (selectedNoteId == null ||
                      !notes.any((item) => item.id == selectedNoteId))) {
                selectedNoteId = notes.isEmpty ? null : notes.first.id;
              }
              var selected = datapoints.isEmpty
                  ? null
                  : datapoints.firstWhere(
                      (item) => item.id == selectedId,
                      orElse: () => datapoints.first,
                    );
              final displayName = TextEditingController(
                text:
                    existing?.displayName ??
                    (noteMode
                        ? notes
                              .firstWhere(
                                (item) => item.id == selectedNoteId,
                                orElse: () => notes.first,
                              )
                              .name
                        : selected?.name ?? ''),
              );
              final currentValue = TextEditingController(
                text: noteMode
                    ? notes
                          .firstWhere(
                            (item) => item.id == selectedNoteId,
                            orElse: () => notes.first,
                          )
                          .text
                    : (selected?.currentValue.isEmpty ?? true
                          ? '-'
                          : selected!.currentValue),
              );
              var showValue = existing?.showValue ?? true;
              var showIndicators = existing?.showIndicators ?? true;
              String? formError;
              final saved = await showDialog<bool>(
                context: dialogContext,
                builder: (setContext) => StatefulBuilder(
                  builder: (context, setState) => AlertDialog(
                    title: Text('Set Element · Row $row, Column $column'),
                    content: SizedBox(
                      width: 500,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DropdownButtonFormField<String>(
                            value: noteMode ? 'note' : 'datapoint',
                            decoration: const InputDecoration(
                              labelText: 'Element Type *',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'datapoint',
                                child: Text('Datapoint'),
                              ),
                              DropdownMenuItem(
                                value: 'note',
                                child: Text('Note'),
                              ),
                            ],
                            onChanged: (value) {
                              if (value == null) return;
                              if (value == 'note' && notes.isEmpty) {
                                setState(
                                  () => formError = 'Add a Note before assigning one to a panel.',
                                );
                                return;
                              }
                              if (value == 'datapoint' && datapoints.isEmpty) {
                                setState(
                                  () => formError = 'Add an active Datapoint before assigning one to a panel.',
                                );
                                return;
                              }
                              setState(() {
                                formError = null;
                                noteMode = value == 'note';
                                if (noteMode) {
                                  selectedNoteId ??= notes.isEmpty
                                      ? null
                                      : notes.first.id;
                                  final note = notes.firstWhere(
                                    (item) => item.id == selectedNoteId,
                                    orElse: () => notes.first,
                                  );
                                  currentValue.text = note.text;
                                  displayName.text = note.name;
                                } else {
                                  selectedId ??= datapoints.isEmpty
                                      ? null
                                      : datapoints.first.id;
                                  final point = datapoints.firstWhere(
                                    (item) => item.id == selectedId,
                                    orElse: () => datapoints.first,
                                  );
                                  currentValue.text = point.currentValue.isEmpty
                                      ? '-'
                                      : point.currentValue;
                                  displayName.text = point.name;
                                }
                              });
                            },
                          ),
                          const SizedBox(height: 10),
                          if (!noteMode)
                            DropdownButtonFormField<int>(
                              value: selectedId,
                              decoration: const InputDecoration(
                                labelText: 'Active Datapoint *',
                              ),
                              items: datapoints
                                  .map(
                                    (item) => DropdownMenuItem(
                                      value: item.id,
                                      child: Text(
                                        '${item.name} - ${item.deviceName}',
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (value) {
                                if (value == null) return;
                                selected = datapoints.firstWhere(
                                  (item) => item.id == value,
                                );
                                setState(() {
                                  selectedId = value;
                                  currentValue.text =
                                      selected!.currentValue.isEmpty
                                      ? '-'
                                      : selected!.currentValue;
                                  displayName.text = selected!.name;
                                });
                              },
                            ),
                          if (noteMode)
                            DropdownButtonFormField<int>(
                              value: selectedNoteId,
                              decoration: const InputDecoration(
                                labelText: 'Note *',
                              ),
                              items: notes
                                  .map(
                                    (item) => DropdownMenuItem(
                                      value: item.id,
                                      child: Text(item.name),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (value) {
                                if (value == null) return;
                                final note = notes.firstWhere(
                                  (item) => item.id == value,
                                );
                                setState(() {
                                  selectedNoteId = value;
                                  currentValue.text = note.text;
                                  displayName.text = note.name;
                                });
                              },
                            ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: currentValue,
                            readOnly: true,
                            decoration: const InputDecoration(
                              labelText: 'Current Value',
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (!noteMode) ...[
                            TextField(
                              controller: displayName,
                              maxLength: 100,
                              decoration: const InputDecoration(
                                labelText: 'Name *',
                              ),
                            ),
                            CheckboxListTile(
                              title: const Text('Show Value'),
                              value: showValue,
                              onChanged: (value) =>
                                  setState(() => showValue = value ?? true),
                              contentPadding: EdgeInsets.zero,
                            ),
                            CheckboxListTile(
                              title: const Text('Show Indicators'),
                              value: showIndicators,
                              onChanged: (value) => setState(
                                () => showIndicators = value ?? true,
                              ),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ],
                          if (formError != null)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                formError!,
                                style: const TextStyle(color: Colors.red),
                              ),
                            ),
                        ],
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(setContext, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () async {
                          if (!noteMode &&
                              !RegExp(r'^[A-Za-z0-9 _()\-]{1,100}$')
                                  .hasMatch(displayName.text.trim())) {
                            setState(() => formError = 'Enter a valid name.');
                            return;
                          }
                          try {
                            await widget.api.setPanelDatapoint(panel.id, {
                              'row_number': row,
                              'column_number': column,
                              'datapoint_id': noteMode ? null : selectedId,
                              'note_id': noteMode ? selectedNoteId : null,
                              'display_name': displayName.text.trim(),
                              'show_value': showValue,
                              'show_indicators': showIndicators,
                            });
                            if (setContext.mounted)
                              Navigator.pop(setContext, true);
                          } catch (e) {
                            setState(
                              () => formError = e.toString().replaceFirst(
                                'Exception: ',
                                '',
                              ),
                            );
                          }
                        },
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                ),
              );
              displayName.dispose();
              currentValue.dispose();
              if (saved == true) {
                final refreshed = await widget.api.panelDatapoints(panel.id);
                if (dialogContext.mounted)
                  setDialogState(() {
                    slots
                      ..clear()
                      ..addAll(refreshed);
                  });
              }
            }

            Future<void> deleteTile(PanelDatapointItem slot) async {
              try {
                await widget.api.deletePanelDatapoint(slot.id);
                final refreshed = await widget.api.panelDatapoints(panel.id);
                if (dialogContext.mounted)
                  setDialogState(() {
                    slots
                      ..clear()
                      ..addAll(refreshed);
                  });
              } catch (e) {
                if (dialogContext.mounted)
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    SnackBar(
                      content: Text(
                        e.toString().replaceFirst('Exception: ', ''),
                      ),
                    ),
                  );
              }
            }

            return AlertDialog(
              title: Text('Panel Elements · ${panel.name}'),
              content: SizedBox(
                width: 820,
                child: SingleChildScrollView(
                  child: Column(
                    children: List.generate(panel.maxRows, (rowIndex) {
                      final row = rowIndex + 1;
                      return Row(
                        children: List.generate(panel.maxColumns, (
                          columnIndex,
                        ) {
                          final column = columnIndex + 1;
                          final slot = slotAt(row, column);
                          return Expanded(
                            child: Card(
                              margin: const EdgeInsets.all(5),
                              child: SizedBox(
                                height: 135,
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              'Row $row · Col $column',
                                              style: const TextStyle(
                                                color: muted,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Set Element',
                                            onPressed: () =>
                                                setTile(row, column, slot),
                                            icon: const Icon(
                                              Icons.add_circle_outline,
                                              size: 20,
                                            ),
                                          ),
                                          if (slot != null)
                                            IconButton(
                                              tooltip: 'Delete Element',
                                              onPressed: () => deleteTile(slot),
                                              icon: const Icon(
                                                Icons.delete_outline,
                                                size: 20,
                                              ),
                                            ),
                                        ],
                                      ),
                                      const Divider(height: 8),
                                      Text(
                                        slot?.displayName ?? 'Empty tile',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (slot != null)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            top: 5,
                                          ),
                                          child: Text(
                                            slot.elementType.toLowerCase() ==
                                                    'note'
                                                ? slot.noteText
                                                : slot.datapointName,
                                            style: const TextStyle(
                                              color: muted,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      );
                    }),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        ),
      );
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Frame(
    title: 'Panels',
    subtitle: 'Create and manage monitoring panels.',
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: search,
                    onSubmitted: (_) => load(),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.dashboard_outlined),
                      labelText: 'Search panels',
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                FilledButton.icon(
                  onPressed: () => edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Panel'),
                ),
              ],
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            if (loading)
              const Padding(
                padding: EdgeInsets.all(28),
                child: CircularProgressIndicator(),
              )
            else if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Text('No panels found.'),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  sortColumnIndex: {
                    'name': 1,
                    'description': 2,
                    'status': 3,
                    'max_rows': 4,
                    'max_columns': 5,
                  }[sort],
                  sortAscending: !descending,
                  columns: [
                    const DataColumn(label: Text('#')),
                    DataColumn(
                      label: const Text('Name'),
                      onSort: (_, __) => changeSort('name'),
                    ),
                    DataColumn(
                      label: const Text('Description'),
                      onSort: (_, __) => changeSort('description'),
                    ),
                    DataColumn(
                      label: const Text('Status'),
                      onSort: (_, __) => changeSort('status'),
                    ),
                    DataColumn(
                      label: const Text('Max Rows'),
                      onSort: (_, __) => changeSort('max_rows'),
                    ),
                    DataColumn(
                      label: const Text('Max Columns'),
                      onSort: (_, __) => changeSort('max_columns'),
                    ),
                    const DataColumn(label: Text('Actions')),
                  ],
                  rows: items.asMap().entries.map((entry) {
                    final item = entry.value;
                    return DataRow(
                      cells: [
                        DataCell(Text('${entry.key + 1}')),
                        DataCell(
                          Text(
                            item.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        DataCell(
                          SizedBox(width: 260, child: Text(item.description)),
                        ),
                        DataCell(Text(item.status)),
                        DataCell(Text('${item.maxRows}')),
                        DataCell(Text('${item.maxColumns}')),
                        DataCell(
                          Row(
                            children: [
                              IconButton(
                                tooltip: 'Edit',
                                onPressed: () => edit(item),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Datapoints',
                                onPressed: () => openDatapoints(item),
                                icon: const Icon(Icons.grid_view_outlined),
                              ),
                              IconButton(
                                tooltip: 'Delete',
                                onPressed: () => remove(item),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class ContactsPage extends StatefulWidget {
  const ContactsPage({super.key, required this.api});
  final ApiClient api;
  @override
  State<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends State<ContactsPage> {
  final search = TextEditingController();
  List<ContactItem> items = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final result = await widget.api.contacts(q: search.text.trim());
      if (mounted)
        setState(() {
          items = result;
          loading = false;
          error = null;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          loading = false;
          error = e.toString().replaceFirst('Exception: ', '');
        });
    }
  }

  Future<void> edit([ContactItem? item]) async {
    final shortname = TextEditingController(text: item?.shortname ?? '');
    final fullname = TextEditingController(text: item?.fullname ?? '');
    final email = TextEditingController(text: item?.email ?? '');
    final mobile = TextEditingController(text: item?.mobile ?? '');
    final whatsapp = TextEditingController(text: item?.whatsapp ?? '');
    var status = item?.status ?? 'active';
    String? formError;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text(item == null ? 'Add Contact' : 'Edit Contact'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: shortname,
                    decoration: const InputDecoration(labelText: 'Shortname *'),
                  ),
                  TextField(
                    controller: fullname,
                    decoration: const InputDecoration(labelText: 'Fullname *'),
                  ),
                  TextField(
                    controller: email,
                    decoration: const InputDecoration(
                      labelText: 'Email address *',
                    ),
                  ),
                  TextField(
                    controller: mobile,
                    decoration: const InputDecoration(
                      labelText: 'Mobile Number',
                    ),
                  ),
                  TextField(
                    controller: whatsapp,
                    decoration: const InputDecoration(
                      labelText: 'Whatsapp Number',
                    ),
                  ),
                  DropdownButtonFormField<String>(
                    value: status,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: const [
                      DropdownMenuItem(value: 'active', child: Text('Active')),
                      DropdownMenuItem(
                        value: 'inactive',
                        child: Text('Inactive'),
                      ),
                    ],
                    onChanged: (value) =>
                        setDialog(() => status = value ?? 'active'),
                  ),
                  if (formError != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          formError!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (shortname.text.trim().isEmpty ||
                    fullname.text.trim().isEmpty ||
                    !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                        .hasMatch(email.text.trim())) {
                  setDialog(
                    () => formError =
                        'Shortname, fullname, and a valid email are required.',
                  );
                  return;
                }
                try {
                  final data = {
                    'shortname': shortname.text.trim(),
                    'fullname': fullname.text.trim(),
                    'email_address': email.text.trim(),
                    'mobile_number': mobile.text.trim(),
                    'whatsapp_number': whatsapp.text.trim(),
                    'status': status,
                  };
                  if (item == null) {
                    await widget.api.createContact(data);
                  } else {
                    await widget.api.updateContact(item.id, data);
                  }
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  setDialog(
                    () => formError = e.toString().replaceFirst(
                      'Exception: ',
                      '',
                    ),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    for (final controller in [shortname, fullname, email, mobile, whatsapp]) {
      controller.dispose();
    }
    if (saved == true) load();
  }

  Future<void> remove(ContactItem item) async {
    try {
      await widget.api.deleteContact(item.id);
      load();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Frame(
    title: 'Contacts',
    subtitle: 'Manage notification contacts.',
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: search,
                    onSubmitted: (_) => load(),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.contacts_outlined),
                      labelText: 'Search contacts',
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                FilledButton.icon(
                  onPressed: () => edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Contact'),
                ),
              ],
            ),
            if (error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            if (loading)
              const CircularProgressIndicator()
            else if (items.isEmpty)
              const Text('No contacts found.')
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  dataRowMinHeight: 56,
                  dataRowMaxHeight: double.infinity,
                  columns: const [
                    DataColumn(label: Text('#')),
                    DataColumn(label: Text('Shortname')),
                    DataColumn(label: Text('Fullname')),
                    DataColumn(label: Text('Email address')),
                    DataColumn(label: Text('Mobile Number')),
                    DataColumn(label: Text('Whatsapp Number')),
                    DataColumn(label: Text('Status')),
                    DataColumn(label: Text('Actions')),
                  ],
                  rows: items.asMap().entries.map((entry) {
                    final item = entry.value;
                    return DataRow(
                      cells: [
                        DataCell(Text('${entry.key + 1}')),
                        DataCell(Text(item.shortname)),
                        DataCell(Text(item.fullname)),
                        DataCell(Text(item.email)),
                        DataCell(Text(item.mobile)),
                        DataCell(Text(item.whatsapp)),
                        DataCell(Text(item.status)),
                        DataCell(
                          Row(
                            children: [
                              IconButton(
                                tooltip: 'Edit',
                                onPressed: () => edit(item),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Delete',
                                onPressed: () => remove(item),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class ContactGroupsPage extends StatefulWidget {
  const ContactGroupsPage({super.key, required this.api});
  final ApiClient api;
  @override
  State<ContactGroupsPage> createState() => _ContactGroupsPageState();
}

class _ContactGroupsPageState extends State<ContactGroupsPage> {
  final search = TextEditingController();
  List<ContactGroupItem> items = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final result = await widget.api.contactGroups(q: search.text.trim());
      if (mounted)
        setState(() {
          items = result;
          loading = false;
          error = null;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          loading = false;
          error = e.toString().replaceFirst('Exception: ', '');
        });
    }
  }

  Future<void> edit([ContactGroupItem? item]) async {
    final name = TextEditingController(text: item?.name ?? '');
    final description = TextEditingController(text: item?.description ?? '');
    var status = item?.status ?? 'active';
    String? formError;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text(
            item == null ? 'Add Contact Group' : 'Edit Contact Group',
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Group Name *'),
                ),
                TextField(
                  controller: description,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                DropdownButtonFormField<String>(
                  value: status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: const [
                    DropdownMenuItem(value: 'active', child: Text('Active')),
                    DropdownMenuItem(
                      value: 'inactive',
                      child: Text('Inactive'),
                    ),
                  ],
                  onChanged: (value) =>
                      setDialog(() => status = value ?? 'active'),
                ),
                if (formError != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formError!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (name.text.trim().isEmpty) {
                  setDialog(() => formError = 'Group Name is required.');
                  return;
                }
                try {
                  final data = {
                    'group_name': name.text.trim(),
                    'description': description.text.trim(),
                    'status': status,
                  };
                  if (item == null) {
                    await widget.api.createContactGroup(data);
                  } else {
                    await widget.api.updateContactGroup(item.id, data);
                  }
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  setDialog(
                    () => formError = e.toString().replaceFirst(
                      'Exception: ',
                      '',
                    ),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    description.dispose();
    if (saved == true) load();
  }

  Future<void> remove(ContactGroupItem item) async {
    try {
      await widget.api.deleteContactGroup(item.id);
      load();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
    }
  }

  Future<void> members(ContactGroupItem item) async {
    final contacts = await widget.api.contacts();
    var assigned = await widget.api.groupContacts(item.id);
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) {
          final assignedIds = assigned.map((contact) => contact.id).toSet();
          final available = contacts
              .where(
                (contact) =>
                    contact.status == 'active' &&
                    !assignedIds.contains(contact.id),
              )
              .toList();
          return AlertDialog(
            title: Text('Contacts · ${item.name}'),
            content: SizedBox(
              width: 560,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int>(
                    decoration: const InputDecoration(labelText: 'Add contact'),
                    items: available
                        .map(
                          (contact) => DropdownMenuItem(
                            value: contact.id,
                            child: Text(
                              '${contact.fullname} (${contact.shortname})',
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (id) async {
                      if (id == null) return;
                      try {
                        await widget.api.addGroupContact(item.id, id);
                        assigned = await widget.api.groupContacts(item.id);
                        setDialog(() {});
                      } catch (e) {
                        if (ctx.mounted)
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text(
                                e.toString().replaceFirst('Exception: ', ''),
                              ),
                            ),
                          );
                      }
                    },
                  ),
                  const Divider(),
                  if (assigned.isEmpty)
                    const Text('No contacts in this group.')
                  else
                    ...assigned.map(
                      (contact) => ListTile(
                        title: Text(contact.fullname),
                        subtitle: Text(
                          '${contact.shortname} · ${contact.email}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () async {
                            if (contact.membershipId != null) {
                              await widget.api.removeGroupContact(
                                contact.membershipId!,
                              );
                            }
                            assigned = await widget.api.groupContacts(item.id);
                            setDialog(() {});
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
    load();
  }

  @override
  Widget build(BuildContext context) => Frame(
    title: 'Contact Groups',
    subtitle: 'Organize contacts for notifications.',
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: search,
                    onSubmitted: (_) => load(),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.group_outlined),
                      labelText: 'Search contact groups',
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                FilledButton.icon(
                  onPressed: () => edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Contact Group'),
                ),
              ],
            ),
            if (error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            if (loading)
              const CircularProgressIndicator()
            else if (items.isEmpty)
              const Text('No contact groups found.')
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  dataRowMinHeight: 56,
                  columns: const [
                    DataColumn(label: Text('#')),
                    DataColumn(label: Text('Group Name')),
                    DataColumn(label: Text('Description')),
                    DataColumn(label: Text('Contacts')),
                    DataColumn(label: Text('Status')),
                    DataColumn(label: Text('Actions')),
                  ],
                  rows: items.asMap().entries.map((entry) {
                    final item = entry.value;
                    return DataRow(
                      cells: [
                        DataCell(Text('${entry.key + 1}')),
                        DataCell(Text(item.name)),
                        DataCell(
                          SizedBox(width: 260, child: Text(item.description)),
                        ),
                        DataCell(Text('${item.contactCount}')),
                        DataCell(Text(item.status)),
                        DataCell(
                          Row(
                            children: [
                              IconButton(
                                tooltip: 'Contacts',
                                onPressed: () => members(item),
                                icon: const Icon(Icons.contacts_outlined),
                              ),
                              IconButton(
                                tooltip: 'Edit',
                                onPressed: () => edit(item),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Delete',
                                onPressed: () => remove(item),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class NotificationProfilesPage extends StatefulWidget {
  const NotificationProfilesPage({super.key, required this.api});
  final ApiClient api;
  @override
  State<NotificationProfilesPage> createState() =>
      _NotificationProfilesPageState();
}

class _NotificationProfilesPageState extends State<NotificationProfilesPage> {
  final search = TextEditingController();
  List<NotificationProfileItem> items = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final result = await widget.api.notificationProfiles(
        q: search.text.trim(),
      );
      if (mounted)
        setState(() {
          items = result;
          loading = false;
          error = null;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          loading = false;
          error = e.toString().replaceFirst('Exception: ', '');
        });
    }
  }

  Future<void> edit([NotificationProfileItem? item]) async {
    const flagColors = [
      'Green',
      'Red',
      'Yellow',
      'Orange',
      'Blue',
      'Grey',
      'Black',
      'White',
    ];
    const icons = [
      'Thumbsup',
      'Thumbsdown',
      'Fire',
      'Rain',
      'Sun',
      'Happyface',
      'Sadface',
      'Normalface',
    ];
    final name = TextEditingController(text: item?.name ?? '');
    final description = TextEditingController(text: item?.description ?? '');
    final maxNotifications = TextEditingController(
      text: '${item?.maxNotifications ?? 1}',
    );
    final notificationInterval = TextEditingController(
      text: '${item?.notificationInterval ?? 30}',
    );
    var status = item?.status ?? 'active';
    var notifyChanges = item?.notifyOnIndicatorChanges ?? true;
    var notifyOffline = item?.notifyWhenOffline ?? false;
    var notifyOnline = item?.notifyWhenOnline ?? false;
    var selectedFlagColors = <String>{
      ...(item?.notifyFlagColors ?? const <String>[]),
    };
    var selectedDotColors = <String>{
      ...(item?.notifyDotColors ?? const <String>[]),
    };
    var selectedIcons = <String>{...(item?.notifyIcons ?? const <String>[])};
    var groups = <DirectoryItem>[];
    var periods = <PeriodItem>[];
    var selectedGroups = <int>{
      ...(item?.contactGroups.map((group) => group.id) ?? const <int>[]),
    };
    int? selectedPeriod = item?.periodId;
    String? formError;
    try {
      final loaded = await Future.wait([
        widget.api.contactGroups(),
        widget.api.periods(),
      ]);
      groups = (loaded[0] as List<ContactGroupItem>)
          .where((group) => group.status == 'active')
          .map(
            (group) => DirectoryItem(
              id: group.id,
              name: group.name,
              description: group.description,
            ),
          )
          .toList();
      periods = (loaded[1] as List<PeriodItem>)
          .where((period) => period.status == 'active')
          .toList();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      return;
    }
    if (!mounted) return;
    Widget multiSelect(
      String title,
      List<String> options,
      Set<String> selected,
      void Function(String, bool) toggle,
      StateSetter setDialog,
    ) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Text(title, style: Theme.of(context).textTheme.titleSmall),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 0,
          children: options
              .map(
                (option) => FilterChip(
                  label: Text(option),
                  selected: selected.contains(option),
                  onSelected: (value) => setDialog(() => toggle(option, value)),
                ),
              )
              .toList(),
        ),
      ],
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text(
            item == null
                ? 'Add Notification Profile'
                : 'Edit Notification Profile',
          ),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Name *'),
                  ),
                  TextField(
                    controller: description,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int?>(
                    value: selectedPeriod,
                    decoration: const InputDecoration(labelText: 'Period'),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('None'),
                      ),
                      ...periods.map(
                        (period) => DropdownMenuItem<int?>(
                          value: period.id,
                          child: Text(period.name),
                        ),
                      ),
                    ],
                    onChanged: (value) =>
                        setDialog(() => selectedPeriod = value),
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Contact Groups',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  if (groups.isEmpty)
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('No active contact groups available.'),
                    )
                  else
                    ...groups.map(
                      (group) => CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(group.name),
                        value: selectedGroups.contains(group.id),
                        onChanged: (value) => setDialog(() {
                          if (value == true)
                            selectedGroups.add(group.id);
                          else
                            selectedGroups.remove(group.id);
                        }),
                      ),
                    ),
                  const Divider(height: 28),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Advanced',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Notify On Indicator Changes'),
                    value: notifyChanges,
                    onChanged: (value) =>
                        setDialog(() => notifyChanges = value),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Notify When Offline'),
                    value: notifyOffline,
                    onChanged: (value) =>
                        setDialog(() => notifyOffline = value),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Notify When Online'),
                    value: notifyOnline,
                    onChanged: (value) => setDialog(() => notifyOnline = value),
                  ),
                  multiSelect(
                    'Notify When Flag Color',
                    flagColors,
                    selectedFlagColors,
                    (value, selected) {
                      if (selected)
                        selectedFlagColors.add(value);
                      else
                        selectedFlagColors.remove(value);
                    },
                    setDialog,
                  ),
                  const SizedBox(height: 10),
                  multiSelect(
                    'Notify When Dot Color',
                    flagColors,
                    selectedDotColors,
                    (value, selected) {
                      if (selected)
                        selectedDotColors.add(value);
                      else
                        selectedDotColors.remove(value);
                    },
                    setDialog,
                  ),
                  const SizedBox(height: 10),
                  multiSelect('Notify When Icon', icons, selectedIcons, (
                    value,
                    selected,
                  ) {
                    if (selected)
                      selectedIcons.add(value);
                    else
                      selectedIcons.remove(value);
                  }, setDialog),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: maxNotifications,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Max Notifications *',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: notificationInterval,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Notification Interval (minutes) *',
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (formError != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formError!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final max = int.tryParse(maxNotifications.text.trim());
                final interval = int.tryParse(notificationInterval.text.trim());
                if (name.text.trim().isEmpty ||
                    !RegExp(r'^[A-Za-z0-9 _()\-]{1,100}$')
                        .hasMatch(name.text.trim())) {
                  setDialog(() => formError = 'Enter a valid name.');
                  return;
                }
                if (max == null ||
                    max < 1 ||
                    interval == null ||
                    interval < 1) {
                  setDialog(
                    () => formError = 'Max Notifications and Notification Interval must be positive numbers.',
                  );
                  return;
                }
                try {
                  final data = {
                    'name': name.text.trim(),
                    'description': description.text.trim(),
                    'period_id': selectedPeriod,
                    'contact_group_ids': selectedGroups.toList(),
                    'status': status,
                    'notify_on_indicator_changes': notifyChanges,
                    'notify_when_offline': notifyOffline,
                    'notify_when_online': notifyOnline,
                    'notify_flag_colors': selectedFlagColors.toList(),
                    'notify_dot_colors': selectedDotColors.toList(),
                    'notify_icons': selectedIcons.toList(),
                    'max_notifications': max,
                    'notification_interval': interval,
                  };
                  if (item == null)
                    await widget.api.createNotificationProfile(data);
                  else
                    await widget.api.updateNotificationProfile(item.id, data);
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  setDialog(
                    () => formError = e.toString().replaceFirst(
                      'Exception: ',
                      '',
                    ),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    description.dispose();
    maxNotifications.dispose();
    notificationInterval.dispose();
    if (saved == true) load();
  }

  Future<void> remove(NotificationProfileItem item) async {
    try {
      await widget.api.deleteNotificationProfile(item.id);
      load();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Frame(
    title: 'Notification Profiles',
    subtitle: 'Choose contact groups and a schedule for notifications.',
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: search,
                    onSubmitted: (_) => load(),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.notifications_outlined),
                      labelText: 'Search profiles',
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                FilledButton.icon(
                  onPressed: () => edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Profile'),
                ),
              ],
            ),
            if (error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            if (loading)
              const CircularProgressIndicator()
            else if (items.isEmpty)
              const Text('No notification profiles found.')
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  dataRowMinHeight: 56,
                  dataRowMaxHeight: 84,
                  columns: const [
                    DataColumn(label: Text('#')),
                    DataColumn(label: Text('Name')),
                    DataColumn(label: Text('Description')),
                    DataColumn(label: Text('Contact Groups')),
                    DataColumn(label: Text('Period')),
                    DataColumn(label: Text('Status')),
                    DataColumn(label: Text('Actions')),
                  ],
                  rows: items.asMap().entries.map((entry) {
                    final item = entry.value;
                    final visibleGroups = item.contactGroups
                        .take(2)
                        .map((group) => Text(group.name))
                        .toList();
                    if (item.contactGroups.length > 2) {
                      visibleGroups.add(
                        const Text(
                          '… more',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Colors.blueGrey,
                          ),
                        ),
                      );
                    }
                    return DataRow(
                      cells: [
                        DataCell(Text('${entry.key + 1}')),
                        DataCell(Text(item.name)),
                        DataCell(
                          SizedBox(width: 240, child: Text(item.description)),
                        ),
                        DataCell(
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: visibleGroups,
                          ),
                        ),
                        DataCell(Text(item.periodName)),
                        DataCell(Text(item.status)),
                        DataCell(
                          Row(
                            children: [
                              IconButton(
                                tooltip: 'Edit',
                                onPressed: () => edit(item),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Delete',
                                onPressed: () => remove(item),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class PeriodsPage extends StatefulWidget {
  const PeriodsPage({super.key, required this.api});
  final ApiClient api;
  @override
  State<PeriodsPage> createState() => _PeriodsPageState();
}

class _PeriodsPageState extends State<PeriodsPage> {
  static const days = [
    'Sunday',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
  ];
  final search = TextEditingController();
  List<PeriodItem> items = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final result = await widget.api.periods(q: search.text.trim());
      if (mounted)
        setState(() {
          items = result;
          loading = false;
          error = null;
        });
    } catch (e) {
      if (mounted)
        setState(() {
          loading = false;
          error = e.toString().replaceFirst('Exception: ', '');
        });
    }
  }

  Future<void> edit([PeriodItem? item]) async {
    final name = TextEditingController(text: item?.name ?? '');
    final description = TextEditingController(text: item?.description ?? '');
    var status = item?.status ?? 'active';
    String? formError;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text(item == null ? 'Add Period' : 'Edit Period'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Name *'),
                ),
                TextField(
                  controller: description,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                DropdownButtonFormField<String>(
                  value: status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: const [
                    DropdownMenuItem(value: 'active', child: Text('Active')),
                    DropdownMenuItem(
                      value: 'inactive',
                      child: Text('Inactive'),
                    ),
                  ],
                  onChanged: (value) =>
                      setDialog(() => status = value ?? 'active'),
                ),
                if (formError != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formError!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (name.text.trim().isEmpty ||
                    !RegExp(r'^[A-Za-z0-9 _()\-]{1,100}$')
                        .hasMatch(name.text.trim())) {
                  setDialog(() => formError = 'Enter a valid name.');
                  return;
                }
                try {
                  final data = {
                    'name': name.text.trim(),
                    'description': description.text.trim(),
                    'status': status,
                  };
                  if (item == null)
                    await widget.api.createPeriod(data);
                  else
                    await widget.api.updatePeriod(item.id, data);
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  setDialog(
                    () => formError = e.toString().replaceFirst(
                      'Exception: ',
                      '',
                    ),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    description.dispose();
    if (saved == true) load();
  }

  Future<void> remove(PeriodItem item) async {
    try {
      await widget.api.deletePeriod(item.id);
      load();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
    }
  }

  Future<void> editDayTime(PeriodItem period, [PeriodDayTimeItem? item]) async {
    var day = item?.day ?? 'Sunday';
    final start = TextEditingController(text: item?.startTime ?? '09:00');
    final end = TextEditingController(text: item?.endTime ?? '17:00');
    String? formError;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text(
            item == null ? 'Add Day-Time Period' : 'Edit Day-Time Period',
          ),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: day,
                  decoration: const InputDecoration(labelText: 'Day'),
                  items: days
                      .map(
                        (value) =>
                            DropdownMenuItem(value: value, child: Text(value)),
                      )
                      .toList(),
                  onChanged: (value) =>
                      setDialog(() => day = value ?? 'Sunday'),
                ),
                TextField(
                  controller: start,
                  keyboardType: TextInputType.datetime,
                  decoration: const InputDecoration(
                    labelText: 'Start Time (HH:MM)',
                    hintText: '09:00',
                  ),
                ),
                TextField(
                  controller: end,
                  keyboardType: TextInputType.datetime,
                  decoration: const InputDecoration(
                    labelText: 'End Time (HH:MM)',
                    hintText: '17:00',
                  ),
                ),
                if (formError != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formError!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final timePattern = RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$');
                if (!timePattern.hasMatch(start.text.trim()) ||
                    !timePattern.hasMatch(end.text.trim()) ||
                    start.text.trim().compareTo(end.text.trim()) >= 0) {
                  setDialog(
                    () => formError = 'Use valid HH:MM times; End Time must be later than Start Time.',
                  );
                  return;
                }
                try {
                  final data = {
                    'day': day,
                    'start_time': start.text.trim(),
                    'end_time': end.text.trim(),
                  };
                  if (item == null)
                    await widget.api.addPeriodDayTime(period.id, data);
                  else
                    await widget.api.updatePeriodDayTime(item.id, data);
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  setDialog(
                    () => formError = e.toString().replaceFirst(
                      'Exception: ',
                      '',
                    ),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    start.dispose();
    end.dispose();
    if (saved == true) load();
  }

  Future<void> dayTimes(PeriodItem period) async {
    var current = period.dayTimes;
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: Text('Day-Time Periods · ${period.name}'),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: () async {
                      await editDayTime(period);
                      current = (await widget.api.periods())
                          .firstWhere((entry) => entry.id == period.id)
                          .dayTimes;
                      setDialog(() {});
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Add Day-Time'),
                  ),
                ),
                const Divider(),
                if (current.isEmpty)
                  const Text('No day-time periods configured.')
                else
                  ...current.map(
                    (entry) => ListTile(
                      title: Text(
                        '${entry.day} ${entry.startTime} - ${entry.endTime}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Edit',
                            onPressed: () async {
                              await editDayTime(period, entry);
                              current = (await widget.api.periods())
                                  .firstWhere((value) => value.id == period.id)
                                  .dayTimes;
                              setDialog(() {});
                            },
                            icon: const Icon(Icons.edit_outlined),
                          ),
                          IconButton(
                            tooltip: 'Delete',
                            onPressed: () async {
                              await widget.api.deletePeriodDayTime(entry.id);
                              current = (await widget.api.periods())
                                  .firstWhere((value) => value.id == period.id)
                                  .dayTimes;
                              setDialog(() {});
                            },
                            icon: const Icon(Icons.delete_outline),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Frame(
    title: 'Periods',
    subtitle: 'Define recurring day and time periods for notifications.',
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: search,
                    onSubmitted: (_) => load(),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.schedule_outlined),
                      labelText: 'Search periods',
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                FilledButton.icon(
                  onPressed: () => edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Period'),
                ),
              ],
            ),
            if (error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            if (loading)
              const CircularProgressIndicator()
            else if (items.isEmpty)
              const Text('No periods found.')
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  dataRowMinHeight: 56,
                  dataRowMaxHeight: 84,
                  columns: const [
                    DataColumn(label: Text('#')),
                    DataColumn(label: Text('Name')),
                    DataColumn(label: Text('Description')),
                    DataColumn(label: Text('Day-Time Periods')),
                    DataColumn(label: Text('Status')),
                    DataColumn(label: Text('Actions')),
                  ],
                  rows: items.asMap().entries.map((entry) {
                    final item = entry.value;
                    final visibleDayTimes = item.dayTimes
                        .take(2)
                        .map(
                          (time) => Text(
                            '${time.day} ${time.startTime} - ${time.endTime}',
                          ),
                        )
                        .toList();
                    if (item.dayTimes.length > 2) {
                      visibleDayTimes.add(
                        const Text(
                          '… more',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Colors.blueGrey,
                          ),
                        ),
                      );
                    }
                    return DataRow(
                      cells: [
                        DataCell(Text('${entry.key + 1}')),
                        DataCell(Text(item.name)),
                        DataCell(
                          SizedBox(width: 260, child: Text(item.description)),
                        ),
                        DataCell(
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: visibleDayTimes,
                          ),
                        ),
                        DataCell(Text(item.status)),
                        DataCell(
                          Row(
                            children: [
                              IconButton(
                                tooltip: 'Day-Time Periods',
                                onPressed: () => dayTimes(item),
                                icon: const Icon(Icons.schedule_outlined),
                              ),
                              IconButton(
                                tooltip: 'Edit',
                                onPressed: () => edit(item),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Delete',
                                onPressed: () => remove(item),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class NotesPage extends StatefulWidget {
  const NotesPage({super.key, required this.api});
  final ApiClient api;
  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  final search = TextEditingController();
  List<NoteItem> items = [];
  bool loading = true, descending = false;
  String sort = 'name';
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.api.notes(
        q: search.text.trim(),
        sort: sort,
        descending: descending,
      );
      if (mounted) setState(() => items = result);
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void changeSort(String field) {
    setState(() {
      if (sort == field)
        descending = !descending;
      else {
        sort = field;
        descending = false;
      }
    });
    load();
  }

  Future<void> edit([NoteItem? item]) async {
    final name = TextEditingController(text: item?.name ?? '');
    final text = TextEditingController(text: item?.text ?? '');
    final background = TextEditingController(text: item?.backgroundColor ?? '');
    final colspan = TextEditingController(text: '${item?.colspan ?? 0}');
    final rowspan = TextEditingController(text: '${item?.rowspan ?? 0}');
    String? formError;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('${item == null ? 'Add' : 'Edit'} Note'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    maxLength: 50,
                    decoration: const InputDecoration(
                      labelText: 'Name *',
                      helperText: 'Letters, numbers, spaces, dashes, hyphens, semicolons',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: text,
                    maxLength: 250,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Text'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: background,
                    maxLength: 25,
                    decoration: const InputDecoration(
                      labelText: 'Background Color',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: colspan,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Colspan'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: rowspan,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Rowspan'),
                  ),
                  if (formError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formError!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  final nameValue = name.text.trim();
                  final col = int.tryParse(colspan.text.trim());
                  final row = int.tryParse(rowspan.text.trim());
                  if (!RegExp(r'^[A-Za-z0-9 \-;]{1,50}$').hasMatch(nameValue))
                    throw const FormatException('Enter a valid name.');
                  if (text.text.length > 250)
                    throw const FormatException(
                      'Text must not exceed 250 characters.',
                    );
                  if (background.text.trim().length > 25)
                    throw const FormatException(
                      'Background Color must not exceed 25 characters.',
                    );
                  if (col == null || col < 0 || row == null || row < 0)
                    throw const FormatException(
                      'Colspan and Rowspan must be zero or greater.',
                    );
                  final data = {
                    'name': nameValue,
                    'note_text': text.text,
                    'background_color': background.text.trim(),
                    'colspan': col,
                    'rowspan': row,
                  };
                  if (item == null)
                    await widget.api.createNote(data);
                  else
                    await widget.api.updateNote(item.id, data);
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (e) {
                  setDialogState(
                    () => formError = e is FormatException
                        ? e.message
                        : e.toString().replaceFirst('Exception: ', ''),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    text.dispose();
    background.dispose();
    colspan.dispose();
    rowspan.dispose();
    if (saved == true) load();
  }

  Future<void> remove(NoteItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete note?'),
        content: Text('Delete “${item.name}”?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await widget.api.deleteNote(item.id);
        load();
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.toString().replaceFirst('Exception: ', '')),
            ),
          );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Frame(
    title: 'Notes',
    subtitle: 'Manage monitor notes.',
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: search,
                    onSubmitted: (_) => load(),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.note_outlined),
                      labelText: 'Search notes',
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                FilledButton.icon(
                  onPressed: () => edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Note'),
                ),
              ],
            ),
            if (error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            if (loading)
              const Padding(
                padding: EdgeInsets.all(28),
                child: CircularProgressIndicator(),
              )
            else if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Text('No notes found.', style: TextStyle(color: muted)),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  sortColumnIndex: sort == 'name' ? 1 : 0,
                  sortAscending: !descending,
                  columns: [
                    const DataColumn(label: Text('#')),
                    DataColumn(
                      label: const Text('Name'),
                      onSort: (_, __) => changeSort('name'),
                    ),
                    const DataColumn(label: Text('Text')),
                    const DataColumn(label: Text('Background Color')),
                    const DataColumn(label: Text('Colspan')),
                    const DataColumn(label: Text('Rowspan')),
                    const DataColumn(label: Text('Actions')),
                  ],
                  rows: items.asMap().entries.map((entry) {
                    final note = entry.value;
                    return DataRow(
                      cells: [
                        DataCell(Text('${entry.key + 1}')),
                        DataCell(
                          Text(
                            note.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        DataCell(Text(note.text)),
                        DataCell(
                          Text(
                            note.backgroundColor.isEmpty
                                ? '-'
                                : note.backgroundColor,
                          ),
                        ),
                        DataCell(Text('${note.colspan}')),
                        DataCell(Text('${note.rowspan}')),
                        DataCell(
                          Row(
                            children: [
                              IconButton(
                                tooltip: 'Edit',
                                onPressed: () => edit(note),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Delete',
                                onPressed: () => remove(note),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class IndicatorsPage extends StatefulWidget {
  const IndicatorsPage({super.key, required this.api});
  final ApiClient api;
  @override
  State<IndicatorsPage> createState() => _IndicatorsPageState();
}

class _IndicatorsPageState extends State<IndicatorsPage> {
  final search = TextEditingController();
  List<IndicatorItem> items = [];
  bool loading = true;
  bool descending = false;
  String sort = 'name';
  String? error;

  static const rangeTypes = ['Boolean', 'Numeric', 'List', 'Text'];
  static const colors = [
    '',
    'Green',
    'Red',
    'Yellow',
    'Orange',
    'Blue',
    'Grey',
    'Black',
    'White',
  ];
  static const icons = [
    '',
    'Thumbsup',
    'Thumbsdown',
    'Fire',
    'Rain',
    'Sun',
    'Happyface',
    'Sadface',
    'Normalface',
  ];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.api.indicators(
        q: search.text.trim(),
        sort: sort,
        descending: descending,
      );
      if (mounted) setState(() => items = result);
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void changeSort(String field) {
    setState(() {
      if (sort == field)
        descending = !descending;
      else {
        sort = field;
        descending = false;
      }
    });
    load();
  }

  Future<IndicatorRangeItem?> editRange({IndicatorRangeItem? item}) async {
    final name = TextEditingController(text: item?.name ?? '');
    final high = TextEditingController(text: item?.highValue ?? '');
    final low = TextEditingController(text: item?.lowValue ?? '');
    var type = item?.type ?? 'Numeric';
    var flag = item?.flagColor ?? '';
    var dot = item?.dotColor ?? '';
    var icon = item?.icon ?? '';
    String? formError;
    final result = await showDialog<IndicatorRangeItem>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('${item == null ? 'Add' : 'Edit'} Indicator Range'),
          content: SizedBox(
            width: 540,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    maxLength: 50,
                    decoration: const InputDecoration(labelText: 'Name *'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: type,
                    decoration: const InputDecoration(labelText: 'Type *'),
                    items: rangeTypes
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setDialogState(() => type = value!),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: high,
                    decoration: const InputDecoration(
                      labelText: 'High Value *',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: low,
                    decoration: const InputDecoration(labelText: 'Low Value *'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: flag,
                    decoration: const InputDecoration(labelText: 'Flag Color'),
                    items: colors
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value.isEmpty ? 'Unassigned' : value),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setDialogState(() => flag = value ?? ''),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: dot,
                    decoration: const InputDecoration(labelText: 'Dot Color'),
                    items: colors
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value.isEmpty ? 'Unassigned' : value),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setDialogState(() => dot = value ?? ''),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: icon,
                    decoration: const InputDecoration(labelText: 'Icon'),
                    items: icons
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value.isEmpty ? 'Unassigned' : value),
                          ),
                        )
                        .toList(),
                    onChanged: (value) =>
                        setDialogState(() => icon = value ?? ''),
                  ),
                  if (formError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formError!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (!RegExp(r'^[A-Za-z0-9 _\-]{1,50}$')
                        .hasMatch(name.text.trim()) ||
                    high.text.trim().isEmpty ||
                    low.text.trim().isEmpty) {
                  setDialogState(
                    () => formError =
                        'Enter a valid name, high value, and low value.',
                  );
                  return;
                }
                Navigator.pop(
                  dialogContext,
                  IndicatorRangeItem(
                    id: item?.id ?? 0,
                    indicatorId: item?.indicatorId ?? 0,
                    name: name.text.trim(),
                    type: type,
                    highValue: high.text.trim(),
                    lowValue: low.text.trim(),
                    flagColor: flag,
                    dotColor: dot,
                    icon: icon,
                  ),
                );
              },
              child: const Text('Use Range'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    high.dispose();
    low.dispose();
    return result;
  }

  Future<void> edit([IndicatorItem? item]) async {
    final name = TextEditingController(text: item?.name ?? '');
    final description = TextEditingController(text: item?.description ?? '');
    final ranges =
        item?.ranges
            .map(
              (range) => IndicatorRangeItem(
                id: range.id,
                indicatorId: range.indicatorId,
                name: range.name,
                type: range.type,
                highValue: range.highValue,
                lowValue: range.lowValue,
                flagColor: range.flagColor,
                dotColor: range.dotColor,
                icon: range.icon,
              ),
            )
            .toList() ??
        <IndicatorRangeItem>[];
    final deletedRangeIds = <int>[];
    String? formError;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('${item == null ? 'Add' : 'Edit'} Indicator'),
          content: SizedBox(
            width: 780,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    autofocus: true,
                    maxLength: 100,
                    decoration: const InputDecoration(labelText: 'Name *'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: description,
                    maxLength: 200,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description *',
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Indicator Ranges',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: ink,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Add Range',
                        onPressed: () async {
                          final range = await editRange();
                          if (range != null)
                            setDialogState(() => ranges.add(range));
                        },
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ],
                  ),
                  if (ranges.isEmpty)
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          'No ranges added.',
                          style: TextStyle(color: muted),
                        ),
                      ),
                    ),
                  ...ranges.asMap().entries.map((entry) {
                    final range = entry.value;
                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      child: ListTile(
                        title: Text(
                          range.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${range.type}: ${range.lowValue} – ${range.highValue}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Edit Range',
                              onPressed: () async {
                                final updated = await editRange(item: range);
                                if (updated != null)
                                  setDialogState(
                                    () => ranges[entry.key] = updated,
                                  );
                              },
                              icon: const Icon(Icons.edit_outlined),
                            ),
                            IconButton(
                              tooltip: 'Delete Range',
                              onPressed: () => setDialogState(() {
                                if (range.id > 0) deletedRangeIds.add(range.id);
                                ranges.removeAt(entry.key);
                              }),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  if (formError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formError!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (!RegExp(r'^[A-Za-z0-9 _()\-]{1,100}$')
                        .hasMatch(name.text.trim()) ||
                    !RegExp(r'^[A-Za-z0-9 _()\-.,:;]{1,200}$')
                        .hasMatch(description.text.trim())) {
                  setDialogState(
                    () => formError = 'Enter a valid name and description.',
                  );
                  return;
                }
                try {
                  final data = {
                    'name': name.text.trim(),
                    'description': description.text.trim(),
                  };
                  final savedIndicator = item == null
                      ? await widget.api.createIndicator(data)
                      : await widget.api.updateIndicator(item.id, data);
                  for (final id in deletedRangeIds) {
                    await widget.api.deleteIndicatorRange(id);
                  }
                  for (final range in ranges) {
                    final rangeData = {
                      'name': range.name,
                      'type': range.type,
                      'high_value': range.highValue,
                      'low_value': range.lowValue,
                      'flag_color': range.flagColor,
                      'dot_color': range.dotColor,
                      'icon': range.icon,
                    };
                    if (range.id == 0)
                      await widget.api.createIndicatorRange(
                        savedIndicator.id,
                        rangeData,
                      );
                    else
                      await widget.api.updateIndicatorRange(
                        range.id,
                        rangeData,
                      );
                  }
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (e) {
                  setDialogState(
                    () => formError = e.toString().replaceFirst(
                      'Exception: ',
                      '',
                    ),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    description.dispose();
    if (saved == true) load();
  }

  Future<void> remove(IndicatorItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Indicator?'),
        content: Text(
          'This will permanently delete “${item.name}” and its ranges.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await widget.api.deleteIndicator(item.id);
        load();
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.toString().replaceFirst('Exception: ', '')),
            ),
          );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Frame(
    title: 'Indicators',
    subtitle: 'Define ranges and visual states for monitored datapoints.',
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: search,
                    onSubmitted: (_) => load(),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.flag_outlined),
                      labelText: 'Search indicators',
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                FilledButton.icon(
                  onPressed: () => edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Indicator'),
                ),
              ],
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            if (loading)
              const Padding(
                padding: EdgeInsets.all(28),
                child: CircularProgressIndicator(),
              )
            else if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Text('No indicators found.'),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  sortColumnIndex: {'name': 1, 'description': 2}[sort],
                  sortAscending: !descending,
                  columns: [
                    const DataColumn(label: Text('#')),
                    DataColumn(
                      label: const Text('Name'),
                      onSort: (_, __) => changeSort('name'),
                    ),
                    DataColumn(
                      label: const Text('Description'),
                      onSort: (_, __) => changeSort('description'),
                    ),
                    const DataColumn(label: Text('Ranges')),
                    const DataColumn(label: Text('Actions')),
                  ],
                  rows: items.asMap().entries.map((entry) {
                    final item = entry.value;
                    return DataRow(
                      cells: [
                        DataCell(Text('${entry.key + 1}')),
                        DataCell(
                          Text(
                            item.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        DataCell(
                          SizedBox(width: 320, child: Text(item.description)),
                        ),
                        DataCell(Text('${item.ranges.length}')),
                        DataCell(
                          Row(
                            children: [
                              IconButton(
                                tooltip: 'Edit',
                                onPressed: () => edit(item),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Delete',
                                onPressed: () => remove(item),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class DirectoryPage extends StatefulWidget {
  const DirectoryPage({
    super.key,
    required this.kind,
    required this.title,
    required this.singular,
    required this.icon,
    required this.api,
    this.relationChildTitle,
  });
  final String kind;
  final String title;
  final String singular;
  final IconData icon;
  final ApiClient api;
  final String? relationChildTitle;
  @override
  State<DirectoryPage> createState() => _DirectoryPageState();
}

class _DirectoryPageState extends State<DirectoryPage> {
  final search = TextEditingController();
  List<DirectoryItem> items = [];
  bool loading = true;
  bool descending = false;
  String sort = 'name';
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.api.directory(
        widget.kind,
        q: search.text.trim(),
        sort: sort,
        descending: descending,
      );
      if (mounted) setState(() => items = result);
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> edit([DirectoryItem? item]) async {
    final name = TextEditingController(text: item?.name ?? '');
    final description = TextEditingController(text: item?.description ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${item == null ? 'Add' : 'Edit'} ${widget.singular}'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: '${widget.singular} Name',
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: description,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (name.text.trim().isEmpty) return;
              try {
                if (item == null) {
                  await widget.api.createDirectory(
                    widget.kind,
                    name.text.trim(),
                    description.text.trim(),
                  );
                } else {
                  await widget.api.updateDirectory(
                    widget.kind,
                    item.id,
                    name.text.trim(),
                    description.text.trim(),
                  );
                }
                if (dialogContext.mounted) Navigator.pop(dialogContext, true);
              } catch (e) {
                if (dialogContext.mounted)
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    SnackBar(
                      content: Text(
                        e.toString().replaceFirst('Exception: ', ''),
                      ),
                    ),
                  );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    name.dispose();
    description.dispose();
    if (saved == true) load();
  }

  Future<void> remove(DirectoryItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete ${widget.singular}?'),
        content: Text('This will permanently delete “${item.name}”.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await widget.api.deleteDirectory(widget.kind, item.id);
        load();
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.toString().replaceFirst('Exception: ', '')),
            ),
          );
      }
    }
  }

  Future<void> manageRelations(DirectoryItem item) async {
    if (widget.relationChildTitle == null) return;
    try {
      var data = await widget.api.directoryRelations(widget.kind, item.id);
      var members = ((data['items'] as List?) ?? [])
          .map(
            (value) =>
                DirectoryRelationItem.fromJson(value as Map<String, dynamic>),
          )
          .toList();
      var available = ((data['available'] as List?) ?? [])
          .map(
            (value) =>
                DirectoryRelationItem.fromJson(value as Map<String, dynamic>),
          )
          .toList();
      final membershipPath = (data['membership_path'] ?? '').toString();
      int? selectedId;
      final changed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text('${widget.relationChildTitle} in ${item.name}'),
            content: SizedBox(
              width: 520,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: selectedId,
                          hint: Text(
                            'Select ${widget.relationChildTitle!.toLowerCase()}',
                          ),
                          items: available
                              .map(
                                (entry) => DropdownMenuItem<int>(
                                  value: entry.id,
                                  child: Text(entry.name),
                                ),
                              )
                              .toList(),
                          onChanged: (value) =>
                              setDialogState(() => selectedId = value),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        onPressed: selectedId == null
                            ? null
                            : () async {
                                try {
                                  await widget.api.addDirectoryRelation(
                                    widget.kind,
                                    item.id,
                                    selectedId!,
                                  );
                                  data = await widget.api.directoryRelations(
                                    widget.kind,
                                    item.id,
                                  );
                                  setDialogState(() {
                                    members = ((data['items'] as List?) ?? [])
                                        .map(
                                          (value) =>
                                              DirectoryRelationItem.fromJson(
                                                value as Map<String, dynamic>,
                                              ),
                                        )
                                        .toList();
                                    available =
                                        ((data['available'] as List?) ?? [])
                                            .map(
                                              (value) =>
                                                  DirectoryRelationItem.fromJson(
                                                    value
                                                        as Map<String, dynamic>,
                                                  ),
                                            )
                                            .toList();
                                    selectedId = null;
                                  });
                                } catch (e) {
                                  if (dialogContext.mounted)
                                    ScaffoldMessenger.of(dialogContext)
                                        .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              e.toString().replaceFirst(
                                                'Exception: ',
                                                '',
                                              ),
                                            ),
                                          ),
                                        );
                                }
                              },
                        icon: const Icon(Icons.add),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (members.isEmpty)
                    const Text(
                      'No entries assigned.',
                      style: TextStyle(color: muted),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: members.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, index) {
                          final member = members[index];
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(member.name),
                            subtitle: member.description.isEmpty
                                ? null
                                : Text(member.description),
                            trailing: IconButton(
                              tooltip: 'Remove',
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: () async {
                                try {
                                  await widget.api.removeDirectoryRelation(
                                    membershipPath,
                                    member.membershipId,
                                  );
                                  data = await widget.api.directoryRelations(
                                    widget.kind,
                                    item.id,
                                  );
                                  setDialogState(() {
                                    members = ((data['items'] as List?) ?? [])
                                        .map(
                                          (value) =>
                                              DirectoryRelationItem.fromJson(
                                                value as Map<String, dynamic>,
                                              ),
                                        )
                                        .toList();
                                    available =
                                        ((data['available'] as List?) ?? [])
                                            .map(
                                              (value) =>
                                                  DirectoryRelationItem.fromJson(
                                                    value
                                                        as Map<String, dynamic>,
                                                  ),
                                            )
                                            .toList();
                                  });
                                } catch (e) {
                                  if (dialogContext.mounted)
                                    ScaffoldMessenger.of(dialogContext)
                                        .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              e.toString().replaceFirst(
                                                'Exception: ',
                                                '',
                                              ),
                                            ),
                                          ),
                                        );
                                }
                              },
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      );
      if (changed == true) load();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Frame(
    title: widget.title,
    subtitle:
        'Manage your ${widget.title.toLowerCase()} and their descriptions.',
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: search,
                    onSubmitted: (_) => load(),
                    decoration: InputDecoration(
                      prefixIcon: Icon(widget.icon),
                      labelText: 'Search ${widget.title.toLowerCase()}',
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                FilledButton.icon(
                  onPressed: () => edit(),
                  icon: const Icon(Icons.add),
                  label: Text('Add ${widget.singular}'),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(error!, style: const TextStyle(color: Colors.red)),
              ),
            if (loading)
              const Padding(
                padding: EdgeInsets.all(28),
                child: CircularProgressIndicator(),
              )
            else if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Text(
                  'No entries found.',
                  style: TextStyle(color: muted),
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  sortColumnIndex: sort == 'name' ? 1 : 2,
                  sortAscending: !descending,
                  columns: [
                    const DataColumn(label: Text('#')),
                    DataColumn(
                      label: const Text('Name'),
                      onSort: (_, _) {
                        setState(() {
                          sort = 'name';
                          descending = !descending;
                        });
                        load();
                      },
                    ),
                    DataColumn(
                      label: const Text('Description'),
                      onSort: (_, _) {
                        setState(() {
                          sort = 'description';
                          descending = !descending;
                        });
                        load();
                      },
                    ),
                    if (widget.relationChildTitle != null)
                      DataColumn(
                        label: Text('Number of ${widget.relationChildTitle}'),
                      ),
                    const DataColumn(label: Text('Actions')),
                  ],
                  rows: items
                      .asMap()
                      .entries
                      .map(
                        (entry) => DataRow(
                          cells: [
                            DataCell(Text('${entry.key + 1}')),
                            DataCell(
                              Text(
                                entry.value.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            DataCell(
                              SizedBox(
                                width: 360,
                                child: Text(
                                  entry.value.description.isEmpty
                                      ? '—'
                                      : entry.value.description,
                                ),
                              ),
                            ),
                            if (widget.relationChildTitle != null)
                              DataCell(Text('${entry.value.count}')),
                            DataCell(
                              Row(
                                children: [
                                  if (widget.relationChildTitle != null)
                                    IconButton(
                                      tooltip:
                                          'Manage ${widget.relationChildTitle}',
                                      onPressed: () =>
                                          manageRelations(entry.value),
                                      icon: const Icon(Icons.link_outlined),
                                    ),
                                  IconButton(
                                    tooltip: 'Edit',
                                    onPressed: () => edit(entry.value),
                                    icon: const Icon(Icons.edit_outlined),
                                  ),
                                  IconButton(
                                    tooltip: 'Delete',
                                    onPressed: () => remove(entry.value),
                                    icon: const Icon(Icons.delete_outline),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )
                      .toList(),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _UsersState extends State<UserManagement> {
  final search = TextEditingController();
  late List<User> rows = List<User>.from(widget.users);
  bool loading = false;
  bool descending = true;
  int page = 1;
  String sort = 'created_at';
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.api.users(
        q: search.text.trim(),
        page: page,
        sort: sort,
        descending: descending,
      );
      if (mounted) setState(() => rows = result);
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> edit([User? user]) async {
    final name = TextEditingController(text: user?.name ?? '');
    final email = TextEditingController(text: user?.email ?? '');
    final password = TextEditingController();
    final address = TextEditingController(text: user?.address ?? '');
    final city = TextEditingController(text: user?.city ?? '');
    final country = TextEditingController(text: user?.country ?? '');
    final mobile = TextEditingController(text: user?.mobileNumber ?? '');
    Role role = user?.role ?? Role.networkAdmin;
    String status = user?.status ?? 'pending';
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('${user == null ? 'Add' : 'Edit'} User'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    autofocus: user == null,
                    decoration: const InputDecoration(labelText: 'Fullname'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: email,
                    enabled: user == null,
                    decoration: const InputDecoration(labelText: 'Email'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: password,
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: user == null
                          ? 'Password'
                          : 'New password (optional)',
                      helperText:
                          '8+ characters, letters, numbers, and a symbol',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: address,
                    decoration: const InputDecoration(
                      labelText: 'Address (optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: city,
                    decoration: const InputDecoration(
                      labelText: 'City (optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: country,
                    decoration: const InputDecoration(
                      labelText: 'Country (optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: mobile,
                    decoration: const InputDecoration(
                      labelText: 'Mobile number (optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<Role>(
                    value: role,
                    decoration: const InputDecoration(labelText: 'User Type'),
                    items: Role.values
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value.label),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setDialogState(() => role = value);
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: status,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: const ['active', 'pending', 'inactive']
                        .map(
                          (value) => DropdownMenuItem(
                            value: value,
                            child: Text(value),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setDialogState(() => status = value);
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  if (name.text.trim().isEmpty ||
                      email.text.trim().isEmpty ||
                      (user == null && password.text.isEmpty))
                    return;
                  final data = {
                    'fullname': name.text.trim(),
                    'email': email.text.trim(),
                    'password': password.text,
                    'address': address.text.trim(),
                    'city': city.text.trim(),
                    'country': country.text.trim(),
                    'mobile_number': mobile.text.trim(),
                    'user_type': role == Role.networkAdmin
                        ? 'network_admin'
                        : role.name,
                    'status': status,
                  };
                  if (user == null) {
                    await widget.api.createUser(data);
                  } else {
                    await widget.api.updateUser(user.id, data);
                  }
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (e) {
                  if (dialogContext.mounted)
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      SnackBar(
                        content: Text(
                          e.toString().replaceFirst('Exception: ', ''),
                        ),
                      ),
                    );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    email.dispose();
    password.dispose();
    address.dispose();
    city.dispose();
    country.dispose();
    mobile.dispose();
    if (saved == true) {
      widget.onChanged();
      load();
    }
  }

  Future<void> remove(User user) async {
    if (user.status != 'pending' && user.status != 'inactive') return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete user?'),
        content: Text('Delete ${user.name}? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await widget.api.deleteUser(user.id);
        widget.onChanged();
        load();
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.toString().replaceFirst('Exception: ', '')),
            ),
          );
      }
    }
  }

  void changeSort(String field) {
    setState(() {
      if (sort == field)
        descending = !descending;
      else {
        sort = field;
        descending = false;
      }
      page = 1;
    });
    load();
  }

  @override
  Widget build(BuildContext c) {
    return Frame(
      title: 'Users',
      subtitle: 'Search and manage AlertCat accounts. 50 entries per page.',
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: search,
                      onSubmitted: (_) {
                        page = 1;
                        load();
                      },
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        labelText: 'Search fullname or email',
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  FilledButton.icon(
                    onPressed: () => edit(),
                    icon: const Icon(Icons.add),
                    label: const Text('Add User'),
                  ),
                ],
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      error!,
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
                ),
              const SizedBox(height: 18),
              if (loading)
                const Padding(
                  padding: EdgeInsets.all(28),
                  child: CircularProgressIndicator(),
                )
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    sortAscending: !descending,
                    sortColumnIndex: {
                      'fullname': 1,
                      'email': 2,
                      'user_type': 3,
                      'created_at': 4,
                      'status': 5,
                    }[sort],
                    columns: [
                      const DataColumn(label: Text('ID')),
                      DataColumn(
                        label: const Text('Fullname'),
                        onSort: (_, __) => changeSort('fullname'),
                      ),
                      DataColumn(
                        label: const Text('Email'),
                        onSort: (_, __) => changeSort('email'),
                      ),
                      DataColumn(
                        label: const Text('User Type'),
                        onSort: (_, __) => changeSort('user_type'),
                      ),
                      DataColumn(
                        label: const Text('Created Date'),
                        onSort: (_, __) => changeSort('created_at'),
                      ),
                      DataColumn(
                        label: const Text('Status'),
                        onSort: (_, __) => changeSort('status'),
                      ),
                      const DataColumn(label: Text('Actions')),
                    ],
                    rows: rows
                        .map(
                          (u) => DataRow(
                            cells: [
                              DataCell(Text('${u.id}')),
                              DataCell(
                                Text(
                                  u.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              DataCell(Text(u.email)),
                              DataCell(Text(u.role.label)),
                              DataCell(
                                Text(
                                  '${u.created.year}-${u.created.month.toString().padLeft(2, '0')}-${u.created.day.toString().padLeft(2, '0')}',
                                ),
                              ),
                              DataCell(Text(u.status)),
                              DataCell(
                                Row(
                                  children: [
                                    IconButton(
                                      tooltip: 'Edit',
                                      onPressed: () => edit(u),
                                      icon: const Icon(Icons.edit_outlined),
                                    ),
                                    if (u.status == 'pending' ||
                                        u.status == 'inactive')
                                      IconButton(
                                        tooltip: 'Delete',
                                        onPressed: () => remove(u),
                                        icon: const Icon(Icons.delete_outline),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        )
                        .toList(),
                  ),
                ),
              if (!loading)
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text('Page $page'),
                    IconButton(
                      tooltip: 'Previous page',
                      onPressed: page > 1
                          ? () {
                              setState(() => page--);
                              load();
                            }
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    IconButton(
                      tooltip: 'Next page',
                      onPressed: rows.length == 50
                          ? () {
                              setState(() => page++);
                              load();
                            }
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
