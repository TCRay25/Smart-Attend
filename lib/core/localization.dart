import '../models/domain.dart';

enum AppLanguage { en, bn }

class L10n {
  static AppLanguage current = AppLanguage.en;

  static String t(String key, [AppLanguage? language]) {
    final lang = language ?? current;
    return _values[key]?[lang] ?? _values[key]?[AppLanguage.en] ?? key;
  }

  static String role(UserRole role) {
    switch (role) {
      case UserRole.admin:
        return t('admin');
      case UserRole.teacher:
        return t('teacher');
      case UserRole.student:
        return t('student');
    }
  }

  static String attendance(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return t('present');
      case AttendanceStatus.absent:
        return t('absent');
    }
  }

  static String presence(DevicePresenceState state) {
    switch (state) {
      case DevicePresenceState.detected:
        return t('inside_room');
      case DevicePresenceState.uncertain:
      case DevicePresenceState.undetected:
      case DevicePresenceState.offline:
        return t('outside_unknown');
    }
  }

  static const Map<String, Map<AppLanguage, String>> _values = {
    'app_title': {
      AppLanguage.en: 'Smart Attend',
      AppLanguage.bn: 'স্মার্ট অ্যাটেন্ড',
    },
    'tagline': {
      AppLanguage.en: 'Room-verified indoor attendance for modern campuses',
      AppLanguage.bn: 'আধুনিক ক্যাম্পাসের জন্য রুম-ভিত্তিক ইনডোর উপস্থিতি',
    },
    'login': {AppLanguage.en: 'Sign in', AppLanguage.bn: 'সাইন ইন'},
    'logout': {AppLanguage.en: 'Sign out', AppLanguage.bn: 'সাইন আউট'},
    'register': {
      AppLanguage.en: 'Create account',
      AppLanguage.bn: 'অ্যাকাউন্ট তৈরি করুন',
    },
    'identifier': {
      AppLanguage.en: 'University ID / Email',
      AppLanguage.bn: 'আইডি / ইমেইল',
    },
    'password': {AppLanguage.en: 'Password', AppLanguage.bn: 'পাসওয়ার্ড'},
    'confirm_password': {
      AppLanguage.en: 'Confirm password',
      AppLanguage.bn: 'পাসওয়ার্ড নিশ্চিত করুন',
    },
    'full_name': {AppLanguage.en: 'Full name', AppLanguage.bn: 'সম্পূর্ণ নাম'},
    'full_name_bn': {
      AppLanguage.en: 'Name (Bangla)',
      AppLanguage.bn: 'নাম (বাংলা)',
    },
    'phone': {AppLanguage.en: 'Phone', AppLanguage.bn: 'ফোন নম্বর'},
    'student_id': {
      AppLanguage.en: 'Student ID',
      AppLanguage.bn: 'শিক্ষার্থী আইডি',
    },
    'teacher_id': {AppLanguage.en: 'Teacher ID', AppLanguage.bn: 'শিক্ষক আইডি'},
    'email': {AppLanguage.en: 'Email', AppLanguage.bn: 'ইমেইল'},
    'department': {AppLanguage.en: 'Department', AppLanguage.bn: 'বিভাগ'},
    'semester': {AppLanguage.en: 'Semester', AppLanguage.bn: 'সেমিস্টার'},
    'session_label': {
      AppLanguage.en: 'Session / Batch',
      AppLanguage.bn: 'সেশন / ব্যাচ',
    },
    'student': {AppLanguage.en: 'Student', AppLanguage.bn: 'শিক্ষার্থী'},
    'teacher': {AppLanguage.en: 'Teacher', AppLanguage.bn: 'শিক্ষক'},
    'admin': {AppLanguage.en: 'Admin', AppLanguage.bn: 'অ্যাডমিন'},
    'dashboard': {AppLanguage.en: 'Dashboard', AppLanguage.bn: 'ড্যাশবোর্ড'},
    'my_courses': {
      AppLanguage.en: 'My courses',
      AppLanguage.bn: 'আমার কোর্সসমূহ',
    },
    'attendance': {AppLanguage.en: 'Attendance', AppLanguage.bn: 'উপস্থিতি'},
    'attendance_percentage': {
      AppLanguage.en: 'Attendance score',
      AppLanguage.bn: 'উপস্থিতি স্কোর',
    },
    'check_in': {AppLanguage.en: 'Check in', AppLanguage.bn: 'উপস্থিতি দিন'},
    'check_in_now': {
      AppLanguage.en: 'Verify Room Presence',
      AppLanguage.bn: 'রুম অবস্থান যাচাই করুন',
    },
    'present': {AppLanguage.en: 'Present', AppLanguage.bn: 'উপস্থিত'},
    'absent': {AppLanguage.en: 'Absent', AppLanguage.bn: 'অনুপস্থিত'},
    'active_session': {
      AppLanguage.en: 'Live Session',
      AppLanguage.bn: 'চলতি সেশন',
    },
    'no_active_session': {
      AppLanguage.en: 'No active attendance session',
      AppLanguage.bn: 'কোনো চলতি উপস্থিতি সেশন নেই',
    },
    'take_attendance': {
      AppLanguage.en: 'Take Attendance',
      AppLanguage.bn: 'উপস্থিতি নিন',
    },
    'start_session': {
      AppLanguage.en: 'Start Attendance',
      AppLanguage.bn: 'উপস্থিতি শুরু করুন',
    },
    'close_session': {
      AppLanguage.en: 'Close session',
      AppLanguage.bn: 'সেশন বন্ধ করুন',
    },
    'finalize_attendance': {
      AppLanguage.en: 'Finalize Attendance',
      AppLanguage.bn: 'উপস্থিতি সংরক্ষণ করুন',
    },
    'live_attendance': {
      AppLanguage.en: 'Room Device Detection',
      AppLanguage.bn: 'রুম ডিভাইস শনাক্তকরণ',
    },
    'roll_call': {AppLanguage.en: 'Roll call', AppLanguage.bn: 'রোল কল'},
    'manual_mark': {
      AppLanguage.en: 'Manual mark',
      AppLanguage.bn: 'ম্যানুয়াল মার্ক',
    },
    'override_reason': {AppLanguage.en: 'Reason', AppLanguage.bn: 'কারণ'},
    'save': {AppLanguage.en: 'Save', AppLanguage.bn: 'সংরক্ষণ'},
    'cancel': {AppLanguage.en: 'Cancel', AppLanguage.bn: 'বাতিল'},
    'reports': {
      AppLanguage.en: 'Attendance sheet',
      AppLanguage.bn: 'উপস্থিতি শিট',
    },
    'threshold': {AppLanguage.en: 'Threshold', AppLanguage.bn: 'থ্রেশহোল্ড'},
    'at_risk': {AppLanguage.en: 'Below target', AppLanguage.bn: 'ঝুঁকিতে'},
    'offline_queue': {
      AppLanguage.en: 'Offline queue',
      AppLanguage.bn: 'অফলাইন সারি',
    },
    'sync_now': {AppLanguage.en: 'Sync now', AppLanguage.bn: 'এখনই সিঙ্ক করুন'},
    'device': {AppLanguage.en: 'Device', AppLanguage.bn: 'ডিভাইস'},
    'bind_device': {
      AppLanguage.en: 'Bind this device',
      AppLanguage.bn: 'এই ডিভাইস সংযুক্ত করুন',
    },
    'device_bound': {
      AppLanguage.en: 'Device bound',
      AppLanguage.bn: 'ডিভাইস সংযুক্ত',
    },
    'device_pending': {
      AppLanguage.en: 'Device approval pending',
      AppLanguage.bn: 'ডিভাইস অনুমোদন অপেক্ষমাণ',
    },
    'edit_profile': {
      AppLanguage.en: 'Edit Profile',
      AppLanguage.bn: 'প্রোফাইল সম্পাদনা',
    },
    'language': {AppLanguage.en: 'Language', AppLanguage.bn: 'ভাষা'},
    'pending_approvals': {
      AppLanguage.en: 'Pending approvals',
      AppLanguage.bn: 'অপেক্ষমাণ অনুমোদন',
    },
    'approve': {AppLanguage.en: 'Approve', AppLanguage.bn: 'অনুমোদন'},
    'reject': {AppLanguage.en: 'Reject', AppLanguage.bn: 'প্রত্যাখ্যান'},
    'import_csv': {
      AppLanguage.en: 'Import CSV',
      AppLanguage.bn: 'সিএসভি ইমপোর্ট',
    },
    'promotion': {
      AppLanguage.en: 'Semester promotion',
      AppLanguage.bn: 'সেমিস্টার প্রমোশন',
    },
    'promote': {
      AppLanguage.en: 'Promote students',
      AppLanguage.bn: 'শিক্ষার্থী প্রমোশন',
    },
    'from_semester': {
      AppLanguage.en: 'From semester',
      AppLanguage.bn: 'শুরু সেমিস্টার',
    },
    'to_semester': {
      AppLanguage.en: 'To semester',
      AppLanguage.bn: 'শেষ সেমিস্টার',
    },
    'preview': {AppLanguage.en: 'Preview', AppLanguage.bn: 'প্রিভিউ'},
    'confirm': {AppLanguage.en: 'Confirm', AppLanguage.bn: 'নিশ্চিত করুন'},
    'devices': {
      AppLanguage.en: 'Device requests',
      AppLanguage.bn: 'ডিভাইস অনুরোধ',
    },
    'audit_logs': {AppLanguage.en: 'Audit logs', AppLanguage.bn: 'নিরীক্ষা লগ'},
    'room_management': {
      AppLanguage.en: 'Campus & Rooms',
      AppLanguage.bn: 'ক্যাম্পাস ও রুম',
    },
    'set_campus_location': {
      AppLanguage.en: 'Set Campus/Building Location',
      AppLanguage.bn: 'ক্যাম্পাস/ভবন অবস্থান নির্ধারণ',
    },
    'floor_plan_editor': {
      AppLanguage.en: 'Floor-Plan Editor',
      AppLanguage.bn: 'ফ্লোর-প্ল্যান এডিটর',
    },
    'indoor_config': {
      AppLanguage.en: 'Indoor & Attendance Rules',
      AppLanguage.bn: 'ইনডোর ও উপস্থিতি নিয়ম',
    },
    'user_management': {
      AppLanguage.en: 'Users & Roles',
      AppLanguage.bn: 'ব্যবহারকারী ও ভূমিকা',
    },
    'inside_room': {
      AppLanguage.en: 'Inside Room',
      AppLanguage.bn: 'রুমের ভেতরে',
    },
    'outside_unknown': {
      AppLanguage.en: 'Outside / Unknown',
      AppLanguage.bn: 'বাইরে / অজানা',
    },
    'detecting_location': {
      AppLanguage.en: 'Room location detection active…',
      AppLanguage.bn: 'রুম লোকেশন শনাক্তকরণ চলছে…',
    },
    'no_data': {
      AppLanguage.en: 'Nothing here yet',
      AppLanguage.bn: 'এখনো কিছু নেই',
    },
    'retry': {AppLanguage.en: 'Retry', AppLanguage.bn: 'আবার চেষ্টা করুন'},
    'demo_mode': {AppLanguage.en: 'Demo workspace', AppLanguage.bn: 'ডেমো মোড'},
    'create_course': {
      AppLanguage.en: 'Create course',
      AppLanguage.bn: 'কোর্স তৈরি করুন',
    },
    'course_code': {AppLanguage.en: 'Course code', AppLanguage.bn: 'কোর্স কোড'},
    'course_title': {
      AppLanguage.en: 'Course title',
      AppLanguage.bn: 'কোর্সের নাম',
    },
    'section': {AppLanguage.en: 'Section', AppLanguage.bn: 'সেকশন'},
    'room': {AppLanguage.en: 'Room', AppLanguage.bn: 'রুম'},
    'schedule': {AppLanguage.en: 'Schedule', AppLanguage.bn: 'সময়সূচি'},
    'term': {AppLanguage.en: 'Term', AppLanguage.bn: 'টার্ম'},
    'students': {AppLanguage.en: 'students', AppLanguage.bn: 'শিক্ষার্থী'},
    'loading': {AppLanguage.en: 'Loading…', AppLanguage.bn: 'লোড হচ্ছে…'},
    'profile': {AppLanguage.en: 'Profile', AppLanguage.bn: 'প্রোফাইল'},
    'manage': {AppLanguage.en: 'Manage', AppLanguage.bn: 'পরিচালনা'},
    'sheets': {AppLanguage.en: 'Reports', AppLanguage.bn: 'রিপোর্ট'},
    'overview': {AppLanguage.en: 'Overview', AppLanguage.bn: 'সারসংক্ষেপ'},
    'quick_start_attendance': {
      AppLanguage.en: 'Take Attendance',
      AppLanguage.bn: 'উপস্থিতি নিন',
    },
    'account_status': {
      AppLanguage.en: 'Account status',
      AppLanguage.bn: 'অ্যাকাউন্টের অবস্থা',
    },
    'active_status': {AppLanguage.en: 'Active', AppLanguage.bn: 'সক্রিয়'},
    'admin_panel': {
      AppLanguage.en: 'Admin Workspace',
      AppLanguage.bn: 'অ্যাডমিন প্যানেল',
    },
    'teacher_panel': {
      AppLanguage.en: 'Teacher Workspace',
      AppLanguage.bn: 'শিক্ষক প্যানেল',
    },
    'student_panel': {
      AppLanguage.en: 'Student Workspace',
      AppLanguage.bn: 'শিক্ষার্থী প্যানেল',
    },
    'start_class': {
      AppLanguage.en: 'Start Class',
      AppLanguage.bn: 'ক্লাস শুরু করুন',
    },
    'zone_size': {
      AppLanguage.en: 'Zone Size',
      AppLanguage.bn: 'জোন সাইজ',
    },
    'zone_small': {
      AppLanguage.en: 'Small',
      AppLanguage.bn: 'ছোট',
    },
    'zone_medium': {
      AppLanguage.en: 'Medium',
      AppLanguage.bn: 'মাঝারি',
    },
    'zone_large': {
      AppLanguage.en: 'Large',
      AppLanguage.bn: 'বড়',
    },
    'teacher_zone_active': {
      AppLanguage.en: 'Teacher Zone Active',
      AppLanguage.bn: 'শিক্ষক জোন সক্রিয়',
    },
    'ble_advertising': {
      AppLanguage.en: 'BLE Beacon Active',
      AppLanguage.bn: 'BLE বিকন চালু',
    },
    'anchor_refreshed': {
      AppLanguage.en: 'Anchor refreshed',
      AppLanguage.bn: 'অ্যাঙ্কর আপডেট হয়েছে',
    },
    'uncertain': {
      AppLanguage.en: 'Uncertain',
      AppLanguage.bn: 'অনিশ্চিত',
    },
    'give_attendance': {
      AppLanguage.en: 'Give Attendance',
      AppLanguage.bn: 'উপস্থিতি দিন',
    },
    'late': {
      AppLanguage.en: 'Late',
      AppLanguage.bn: 'বিলম্বিত',
    },
    'excused': {
      AppLanguage.en: 'Excused',
      AppLanguage.bn: 'অনুমোদিত ছুটি',
    },
    'under_review': {
      AppLanguage.en: 'Under Review',
      AppLanguage.bn: 'পর্যালোচনাধীন',
    },
    'appeal': {
      AppLanguage.en: 'Appeal',
      AppLanguage.bn: 'আপিল করুন',
    },
    'appeal_absence': {
      AppLanguage.en: 'Appeal Absence',
      AppLanguage.bn: 'অনুপস্থিতির আপিল',
    },
    'appeal_submitted': {
      AppLanguage.en: 'Appeal submitted for teacher review',
      AppLanguage.bn: 'আপিল শিক্ষকের পর্যালোচনার জন্য পাঠানো হয়েছে',
    },
    'exam_eligible': {
      AppLanguage.en: 'Eligible for Exam',
      AppLanguage.bn: 'পরীক্ষার জন্য যোগ্য',
    },
    'exam_ineligible': {
      AppLanguage.en: 'Not Eligible for Exam',
      AppLanguage.bn: 'পরীক্ষার জন্য অযোগ্য',
    },
    'safe_misses': {
      AppLanguage.en: 'Classes you can still miss',
      AppLanguage.bn: 'আরও যত ক্লাস মিস করতে পারবেন',
    },
    'classes_needed': {
      AppLanguage.en: 'Classes needed to reach 75%',
      AppLanguage.bn: '৭৫% হতে আরও যত ক্লাস প্রয়োজন',
    },
    'attendance_calendar': {
      AppLanguage.en: 'Attendance Calendar',
      AppLanguage.bn: 'উপস্থিতি ক্যালেন্ডার',
    },
    'attendance_history': {
      AppLanguage.en: 'Attendance History',
      AppLanguage.bn: 'উপস্থিতির ইতিহাস',
    },
    'history': {
      AppLanguage.en: 'History',
      AppLanguage.bn: 'ইতিহাস',
    },
    'previous_month': {
      AppLanguage.en: 'Previous month',
      AppLanguage.bn: 'আগের মাস',
    },
    'next_month': {
      AppLanguage.en: 'Next month',
      AppLanguage.bn: 'পরের মাস',
    },
    'present_absent_month': {
      AppLanguage.en: 'this month',
      AppLanguage.bn: 'এই মাসে',
    },
    'time_remaining': {
      AppLanguage.en: 'Time remaining',
      AppLanguage.bn: 'অবশিষ্ট সময়',
    },
    'session_ended': {
      AppLanguage.en: 'Session ended',
      AppLanguage.bn: 'সেশন শেষ হয়েছে',
    },
    'ongoing_class': {
      AppLanguage.en: 'Ongoing class',
      AppLanguage.bn: 'চলমান ক্লাস',
    },
    'resume_session': {
      AppLanguage.en: 'Resume session',
      AppLanguage.bn: 'সেশনে ফিরুন',
    },
    'extend_5_min': {
      AppLanguage.en: '+5 min',
      AppLanguage.bn: '+৫ মিনিট',
    },
    'extend_10_min': {
      AppLanguage.en: '+10 min',
      AppLanguage.bn: '+১০ মিনিট',
    },
    'session_extended': {
      AppLanguage.en: 'Session extended',
      AppLanguage.bn: 'সেশনের সময় বাড়ানো হয়েছে',
    },
    'zone_devices': {
      AppLanguage.en: 'Fixed Zone Devices',
      AppLanguage.bn: 'জোন ডিভাইসসমূহ',
    },
    'zone_layout': {
      AppLanguage.en: 'Zone Layout',
      AppLanguage.bn: 'জোন লেআউট',
    },
    'add_device': {
      AppLanguage.en: 'Add Device',
      AppLanguage.bn: 'ডিভাইস যোগ করুন',
    },
    'online': {
      AppLanguage.en: 'Online',
      AppLanguage.bn: 'অনলাইন',
    },
    'offline': {
      AppLanguage.en: 'Offline',
      AppLanguage.bn: 'অফলাইন',
    },
    'live_zone_map': {
      AppLanguage.en: 'Live Zone Map',
      AppLanguage.bn: 'লাইভ জোন ম্যাপ',
    },
    'trilateration_fallback_notice': {
      AppLanguage.en:
          'Fewer than 3 fixed zone devices are online. Falling back to inside/outside zone detection.',
      AppLanguage.bn:
          '৩টির কম ফিক্সড জোন ডিভাইস অনলাইনে আছে। ভেতরে/বাইরে শনাক্তকরণ মোড চালু রয়েছে।',
    },
    'campus_cidrs': {
      AppLanguage.en: 'Allowed Campus IP / CIDR List',
      AppLanguage.bn: 'অনুমোদিত ক্যাম্পাস আইপি / সিআইডিআর',
    },
    'tap_date_hint': {
      AppLanguage.en: 'Tap any date to see session details',
      AppLanguage.bn: 'সেশনের বিবরণ দেখতে যেকোনো তারিখে ট্যাপ করুন',
    },
    'no_classes_on_day': {
      AppLanguage.en: 'No classes recorded on this date.',
      AppLanguage.bn: 'এই তারিখে কোনো ক্লাস রেকর্ড নেই।',
    },
    'recent': {
      AppLanguage.en: 'Recent',
      AppLanguage.bn: 'সাম্প্রতিক',
    },
    'no_present_today': {
      AppLanguage.en: 'No present records today yet',
      AppLanguage.bn: 'আজ এখনো কোনো উপস্থিতির রেকর্ড নেই',
    },
    'today_present_feed': {
      AppLanguage.en: "Today's Present Classes",
      AppLanguage.bn: 'আজকের উপস্থিত ক্লাসসমূহ',
    },
    'no_classes_today': {
      AppLanguage.en: 'No classes today',
      AppLanguage.bn: 'আজ কোনো ক্লাস নেই',
    },
    'today_word': {
      AppLanguage.en: 'today',
      AppLanguage.bn: 'আজ',
    },
    'open_checkin_hint': {
      AppLanguage.en: 'Open Check-in if you are in the classroom',
      AppLanguage.bn: 'আপনি ক্লাসরুমে থাকলে চেক-ইন খুলুন',
    },
    'phone_registered': {
      AppLanguage.en: 'This phone is registered ✓',
      AppLanguage.bn: 'এই ফোনটি নিবন্ধিত আছে ✓',
    },
    'device_pending_banner': {
      AppLanguage.en:
          'This account is linked to another phone. Your request to use this phone has been sent to the admin.',
      AppLanguage.bn:
          'এই অ্যাকাউন্টটি অন্য একটি ফোনের সাথে যুক্ত। এই ফোনটি ব্যবহারের অনুরোধ অ্যাডমিনের কাছে পাঠানো হয়েছে।',
    },
    'device_binding_failed': {
      AppLanguage.en: 'Could not register this phone.',
      AppLanguage.bn: 'এই ফোনটি নিবন্ধন করা যায়নি।',
    },
    'location_permission_title': {
      AppLanguage.en: 'Allow location for attendance',
      AppLanguage.bn: 'উপস্থিতির জন্য লোকেশন অনুমতি দিন',
    },
    'location_permission_body': {
      AppLanguage.en:
          'Location and nearby Wi-Fi signal strength are used to mark attendance when you are in your classroom. It is used for class attendance only.',
      AppLanguage.bn:
          'আপনি ক্লাসরুমে থাকলে উপস্থিতি চিহ্নিত করতে লোকেশন এবং কাছাকাছি ওয়াই-ফাই সিগন্যাল ব্যবহার করা হয়। এটি শুধুমাত্র ক্লাস উপস্থিতির জন্যই ব্যবহৃত হয়।',
    },
    'allow': {
      AppLanguage.en: 'Allow',
      AppLanguage.bn: 'অনুমতি দিন',
    },
    'try_again': {
      AppLanguage.en: 'Try again',
      AppLanguage.bn: 'আবার চেষ্টা করুন',
    },
    'open_settings': {
      AppLanguage.en: 'Open settings',
      AppLanguage.bn: 'সেটিংস খুলুন',
    },
    'turn_on_location': {
      AppLanguage.en: 'Turn on location',
      AppLanguage.bn: 'লোকেশন চালু করুন',
    },
    'location_denied_once_hint': {
      AppLanguage.en:
          'Location permission is needed to verify you are inside your classroom during attendance.',
      AppLanguage.bn:
          'উপস্থিতির সময় আপনি ক্লাসরুমের ভেতরে আছেন তা যাচাই করতে লোকেশন অনুমতি প্রয়োজন।',
    },
    'location_permanently_denied_hint': {
      AppLanguage.en:
          'Location permission was permanently denied. Open app settings to allow location for Smart Attend.',
      AppLanguage.bn:
          'লোকেশন অনুমতি স্থায়ীভাবে বন্ধ করা হয়েছে। স্মার্ট অ্যাটেন্ডের জন্য অনুমতি দিতে অ্যাপ সেটিংস খুলুন।',
    },
    'location_service_off_hint': {
      AppLanguage.en:
          'Your phone Location switch is turned off. Turn on Location to continue.',
      AppLanguage.bn:
          'আপনার ফোনের লোকেশন সুইচ বন্ধ আছে। চালিয়ে যেতে লোকেশন চালু করুন।',
    },
    'location_permission_off': {
      AppLanguage.en: 'Location permission is off',
      AppLanguage.bn: 'লোকেশন অনুমতি বন্ধ আছে',
    },
    'location_permission_label': {
      AppLanguage.en: 'Location permission',
      AppLanguage.bn: 'লোকেশন অনুমতি',
    },
    'on_label': {
      AppLanguage.en: 'On',
      AppLanguage.bn: 'চালু',
    },
    'off_label': {
      AppLanguage.en: 'Off',
      AppLanguage.bn: 'বন্ধ',
    },
    'status_approved': {
      AppLanguage.en: 'Approved',
      AppLanguage.bn: 'অনুমোদিত',
    },
    'status_pending': {
      AppLanguage.en: 'Pending',
      AppLanguage.bn: 'অপেক্ষমাণ',
    },
    'status_suspended': {
      AppLanguage.en: 'Suspended',
      AppLanguage.bn: 'স্থগিত',
    },
    'this_device': {
      AppLanguage.en: 'This device',
      AppLanguage.bn: 'এই ডিভাইস',
    },
    'overall_attendance': {
      AppLanguage.en: 'Overall attendance',
      AppLanguage.bn: 'সামগ্রিক উপস্থিতি',
    },
    'sessions_this_month': {
      AppLanguage.en: 'Sessions this month',
      AppLanguage.bn: 'এই মাসের সেশন',
    },
    'courses_label': {
      AppLanguage.en: 'Courses',
      AppLanguage.bn: 'কোর্সসমূহ',
    },
    'logout_confirm_title': {
      AppLanguage.en: 'Sign out?',
      AppLanguage.bn: 'সাইন আউট করবেন?',
    },
    'logout_confirm_body': {
      AppLanguage.en: 'You will need to sign in again to access Smart Attend.',
      AppLanguage.bn:
          'স্মার্ট অ্যাটেন্ড ব্যবহার করতে আপনাকে আবার সাইন ইন করতে হবে।',
    },
    'admin_id': {
      AppLanguage.en: 'Admin ID',
      AppLanguage.bn: 'অ্যাডমিন আইডি',
    },
    'id_copied': {
      AppLanguage.en: 'ID copied to clipboard',
      AppLanguage.bn: 'আইডি কপি করা হয়েছে',
    },
    'status_rejected': {
      AppLanguage.en: 'Rejected',
      AppLanguage.bn: 'প্রত্যাখ্যাত',
    },
    'no_courses_yet': {
      AppLanguage.en: 'No courses yet',
      AppLanguage.bn: 'এখনো কোনো কোর্স নেই',
    },
    'enrolled_students': {
      AppLanguage.en: 'Enrolled students',
      AppLanguage.bn: 'নিবন্ধিত শিক্ষার্থী',
    },
    'settings_label': {
      AppLanguage.en: 'Settings',
      AppLanguage.bn: 'সেটিংস',
    },
    'pending_admin_approval': {
      AppLanguage.en: 'Pending admin approval',
      AppLanguage.bn: 'অ্যাডমিন অনুমোদনের অপেক্ষায়',
    },
    'logout_confirm_smart_attend': {
      AppLanguage.en: 'Log out of Smart Attend?',
      AppLanguage.bn: 'স্মার্ট অ্যাটেন্ড থেকে লগ আউট করবেন?',
    },
    'log_out_btn': {
      AppLanguage.en: 'Log out',
      AppLanguage.bn: 'লগ আউট',
    },
    'course_students': {
      AppLanguage.en: 'Students',
      AppLanguage.bn: 'শিক্ষার্থীবৃন্দ',
    },
    'add_student': {
      AppLanguage.en: 'Add student',
      AppLanguage.bn: 'শিক্ষার্থী যোগ করুন',
    },
    'retake_manual': {
      AppLanguage.en: 'Retake / Added manually',
      AppLanguage.bn: 'রিটেক / ম্যানুয়ালি যুক্ত',
    },
    'lookup_student': {
      AppLanguage.en: 'Lookup',
      AppLanguage.bn: 'খুঁজুন',
    },
    'student_id_hint': {
      AppLanguage.en: 'Enter student ID (e.g. 2021001)',
      AppLanguage.bn: 'শিক্ষার্থী আইডি লিখুন (যেমন 2021001)',
    },
    'confirm_add_student': {
      AppLanguage.en: 'Confirm & Add',
      AppLanguage.bn: 'নিশ্চিত করে যোগ করুন',
    },
    'remove_student': {
      AppLanguage.en: 'Remove',
      AppLanguage.bn: 'অপসারণ',
    },
    'confirm_remove_title': {
      AppLanguage.en: 'Remove student from course?',
      AppLanguage.bn: 'কোর্স থেকে শিক্ষার্থী অপসারণ করবেন?',
    },
    'no_enrolled_students': {
      AppLanguage.en: 'No students enrolled in this course yet.',
      AppLanguage.bn: 'এই কোর্সে এখনো কোনো শিক্ষার্থী নিবন্ধিত নেই।',
    },
    'home_tab': {
      AppLanguage.en: 'Home',
      AppLanguage.bn: 'হোম',
    },
    'users_tab': {
      AppLanguage.en: 'Users',
      AppLanguage.bn: 'ব্যবহারকারী',
    },
    'semesters_tab': {
      AppLanguage.en: 'Semesters',
      AppLanguage.bn: 'সেমিস্টার',
    },
    'phone_requests': {
      AppLanguage.en: 'Phone requests',
      AppLanguage.bn: 'ফোন অনুরোধ',
    },
    'active_students': {
      AppLanguage.en: 'Active students',
      AppLanguage.bn: 'সক্রিয় শিক্ষার্থী',
    },
    'teachers_label': {
      AppLanguage.en: 'Teachers',
      AppLanguage.bn: 'শিক্ষকবৃন্দ',
    },
    'active_courses': {
      AppLanguage.en: 'Active courses',
      AppLanguage.bn: 'সক্রিয় কোর্স',
    },
    'today_sessions': {
      AppLanguage.en: "Today's sessions",
      AppLanguage.bn: 'আজকের সেশন',
    },
    'today_attendance': {
      AppLanguage.en: "Today's attendance",
      AppLanguage.bn: 'আজকের উপস্থিতি',
    },
    'close_course': {
      AppLanguage.en: 'Close course',
      AppLanguage.bn: 'কোর্স বন্ধ করুন',
    },
    'reopen_course': {
      AppLanguage.en: 'Reopen',
      AppLanguage.bn: 'পুনরায় খুলুন',
    },
    'course_closed_badge': {
      AppLanguage.en: 'Closed',
      AppLanguage.bn: 'বন্ধ',
    },
    'advanced_tools': {
      AppLanguage.en: 'Advanced Tools',
      AppLanguage.bn: 'অ্যাডভান্সড টুলস',
    },
    'default_session_minutes': {
      AppLanguage.en: 'Default session minutes',
      AppLanguage.bn: 'ডিফল্ট সেশন সময় (মিনিট)',
    },
    'offline_grace_seconds': {
      AppLanguage.en: 'Offline grace period (seconds)',
      AppLanguage.bn: 'অফলাইন গ্রেস সময় (সেকেন্ড)',
    },
    'settings_saved': {
      AppLanguage.en: 'Settings saved',
      AppLanguage.bn: 'সেটিংস সংরক্ষিত হয়েছে',
    },
    'keep_screen_open': {
      AppLanguage.en: 'Keep this screen open during the class',
      AppLanguage.bn: 'ক্লাস চলাকালীন এই স্ক্রিনটি খোলা রাখুন',
    },
    'approximate_positions': {
      AppLanguage.en: 'Approximate positions',
      AppLanguage.bn: 'আনুমানিক অবস্থান',
    },
    'capturing_gps_anchor': {
      AppLanguage.en: 'Capturing GPS anchor…',
      AppLanguage.bn: 'জিপিএস অ্যাঙ্কর সংগ্রহ করা হচ্ছে…',
    },
    'ble_permission_explanation': {
      AppLanguage.en:
          'Smart Attend needs Location and Bluetooth permissions to broadcast the classroom zone beacon and capture your room anchor.',
      AppLanguage.bn:
          'শ্রেণিকক্ষের জোন বিকন সম্প্রচার ও অ্যাঙ্কর সংরক্ষণের জন্য লোকেশন ও ব্লুটুথ অনুমতি প্রয়োজন।',
    },
    'zone_small_dims': {
      AppLanguage.en: '~6×8 m',
      AppLanguage.bn: '~৬×৮ মি.',
    },
    'zone_medium_dims': {
      AppLanguage.en: '~10×12 m',
      AppLanguage.bn: '~১০×১২ মি.',
    },
    'zone_large_dims': {
      AppLanguage.en: '~15×20 m',
      AppLanguage.bn: '~১৫×২০ মি.',
    },
    'you_are_in_class': {
      AppLanguage.en: 'You are in class',
      AppLanguage.bn: 'আপনি ক্লাসে আছেন',
    },
    'move_closer_to_teacher': {
      AppLanguage.en: 'Move closer to the teacher',
      AppLanguage.bn: 'শিক্ষকের কাছাকাছি যান',
    },
    'class_ended': {
      AppLanguage.en: 'Class ended',
      AppLanguage.bn: 'ক্লাস শেষ হয়েছে',
    },
    'check_again': {
      AppLanguage.en: 'Check again',
      AppLanguage.bn: 'আবার যাচাই করুন',
    },
    'bluetooth_permission_off': {
      AppLanguage.en:
          'Bluetooth scan permission is off. Enable Nearby devices in Settings for classroom beacon detection.',
      AppLanguage.bn:
          'ব্লুটুথ স্ক্যান অনুমতি বন্ধ আছে। শ্রেণিকক্ষ শনাক্তকরণের জন্য সেটিংস থেকে অনুমতি দিন।',
    },
    'bluetooth_scan_explanation': {
      AppLanguage.en:
          'Location and Bluetooth scan are used only during active classes to verify classroom presence.',
      AppLanguage.bn:
          'শুধুমাত্র চলমান ক্লাসে উপস্থিতি যাচাইয়ের জন্য লোকেশন ও ব্লুটুথ স্ক্যান ব্যবহৃত হয়।',
    },
  };
}
