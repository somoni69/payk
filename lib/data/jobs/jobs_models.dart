import '../api/json_parse.dart';

/// Категории вакансий (11 шт., совпадают с бэкендом `/loyalty-app/jobs/*`).
const List<String> jobCategories = [
  'seller',
  'cashier',
  'cook',
  'waiter',
  'driver',
  'warehouse',
  'accountant',
  'security',
  'cleaning',
  'admin',
  'other',
];

const List<String> jobSchedules = ['full', 'shift', 'part', 'side'];
const List<String> jobExperiences = ['none', '1_3', '3_plus'];
const List<String> jobLanguages = ['tj', 'ru', 'en', 'uz'];
const List<String> jobSorts = ['new', 'salary', 'distance'];

/// Версия текста согласия при отклике (совпадает с `CONSENT_VERSION` бэкенда).
const String jobsConsentVersion = '2026-12-03-draft';

List<String> _stringList(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final item in raw)
      if (item != null && item.toString().trim().isNotEmpty) item.toString(),
  ];
}

double? _doubleOrNull(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString().replaceAll(',', '.'));
}

String _strOr(Object? value, String fallback) {
  final s = asString(value);
  return s.isEmpty ? fallback : s;
}

int _intOr(Object? value, int fallback) => asIntOrNull(value) ?? fallback;

class JobCompanyBrief {
  const JobCompanyBrief({
    required this.storeId,
    required this.name,
    this.logo,
    this.verified = false,
  });

  final int storeId;
  final String name;
  final String? logo;
  final bool verified;

  factory JobCompanyBrief.fromJson(Map<String, dynamic> json) {
    return JobCompanyBrief(
      storeId: asInt(json['store_id']),
      name: asString(json['name']),
      logo: asStringOrNull(json['logo']),
      verified: json['verified'] == true,
    );
  }
}

class JobItem {
  const JobItem({
    required this.id,
    required this.title,
    required this.category,
    required this.salaryKind,
    required this.salaryText,
    required this.company,
    required this.publishedAt,
    this.city,
    this.district,
    this.schedule,
    this.scheduleNote,
    this.pinned = false,
    this.lat,
    this.lng,
    this.favorite = false,
    this.applied = false,
    this.distanceKm,
  });

  final int id;
  final String title;
  final String category;
  final String salaryKind;
  final String salaryText;
  final JobCompanyBrief company;
  final String? city;
  final String? district;
  final String? schedule;
  final String? scheduleNote;
  final String publishedAt;
  final bool pinned;
  final double? lat;
  final double? lng;
  final bool favorite;
  final bool applied;
  final double? distanceKm;

  factory JobItem.fromJson(Map<String, dynamic> json) {
    return JobItem(
      id: asInt(json['id']),
      title: asString(json['title']),
      category: _strOr(json['category'], 'other'),
      salaryKind: _strOr(json['salary_kind'], 'negotiable'),
      salaryText: asString(json['salary_text']),
      company: JobCompanyBrief.fromJson(asMap(json['company'])),
      city: asStringOrNull(json['city']),
      district: asStringOrNull(json['district']),
      schedule: asStringOrNull(json['schedule']),
      scheduleNote: asStringOrNull(json['schedule_note']),
      publishedAt: asString(json['published_at']),
      pinned: json['pinned'] == true,
      lat: _doubleOrNull(json['lat']),
      lng: _doubleOrNull(json['lng']),
      favorite: json['favorite'] == true,
      applied: json['applied'] == true,
      distanceKm: _doubleOrNull(json['distance_km']),
    );
  }
}

class JobCategoryCount {
  const JobCategoryCount({required this.code, required this.count});

  final String code;
  final int count;

  factory JobCategoryCount.fromJson(Map<String, dynamic> json) {
    return JobCategoryCount(
      code: _strOr(json['code'], 'other'),
      count: asInt(json['count']),
    );
  }
}

class JobsCounts {
  const JobsCounts({
    this.applications = 0,
    this.favorites = 0,
    this.unreadChats = 0,
  });

  final int applications;
  final int favorites;
  final int unreadChats;

  factory JobsCounts.fromJson(Map<String, dynamic> json) {
    return JobsCounts(
      applications: asInt(json['applications']),
      favorites: asInt(json['favorites']),
      unreadChats: asInt(json['unread_chats']),
    );
  }
}

class JobsHome {
  const JobsHome({
    required this.categories,
    required this.recommended,
    required this.fresh,
    required this.counts,
  });

  final List<JobCategoryCount> categories;
  final List<JobItem> recommended;
  final List<JobItem> fresh;
  final JobsCounts counts;

  factory JobsHome.fromJson(Map<String, dynamic> json) {
    final catsRaw = json['categories'];
    final recRaw = json['recommended'];
    final freshRaw = json['fresh'];
    return JobsHome(
      categories: catsRaw is List
          ? [for (final c in catsRaw) JobCategoryCount.fromJson(asMap(c))]
          : const [],
      recommended: recRaw is List
          ? [for (final item in recRaw) JobItem.fromJson(asMap(item))]
          : const [],
      fresh: freshRaw is List
          ? [for (final item in freshRaw) JobItem.fromJson(asMap(item))]
          : const [],
      counts: json['counts'] is Map
          ? JobsCounts.fromJson(asMap(json['counts']))
          : const JobsCounts(),
    );
  }
}

class JobsPage {
  const JobsPage({
    required this.items,
    required this.total,
    this.nextCursor,
  });

  final List<JobItem> items;
  final String? nextCursor;
  final int total;

  factory JobsPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    return JobsPage(
      items: rawItems is List
          ? [for (final item in rawItems) JobItem.fromJson(asMap(item))]
          : const [],
      nextCursor: asStringOrNull(json['next_cursor']),
      total: asInt(json['total']),
    );
  }
}

class JobsSearch {
  const JobsSearch({
    this.q,
    this.category,
    this.city,
    this.district,
    this.salaryFrom,
    this.onlySalary = false,
    this.negotiable = false,
    this.schedule,
    this.experience,
    this.lat,
    this.lng,
    this.near = false,
    this.radiusKm,
    this.sort,
    this.cursor,
    this.limit,
  });

  final String? q;
  final String? category;
  final String? city;
  final String? district;
  final int? salaryFrom;
  final bool onlySalary;
  final bool negotiable;
  final String? schedule;
  final String? experience;
  final double? lat;
  final double? lng;
  final bool near;
  final double? radiusKm;
  final String? sort;
  final String? cursor;
  final int? limit;

  static const _sentinel = Object();

  JobsSearch copyWith({
    Object? q = _sentinel,
    Object? category = _sentinel,
    Object? city = _sentinel,
    Object? district = _sentinel,
    Object? salaryFrom = _sentinel,
    bool? onlySalary,
    bool? negotiable,
    Object? schedule = _sentinel,
    Object? experience = _sentinel,
    Object? lat = _sentinel,
    Object? lng = _sentinel,
    bool? near,
    Object? radiusKm = _sentinel,
    Object? sort = _sentinel,
    Object? cursor = _sentinel,
    Object? limit = _sentinel,
  }) {
    return JobsSearch(
      q: identical(q, _sentinel) ? this.q : q as String?,
      category:
          identical(category, _sentinel) ? this.category : category as String?,
      city: identical(city, _sentinel) ? this.city : city as String?,
      district:
          identical(district, _sentinel) ? this.district : district as String?,
      salaryFrom: identical(salaryFrom, _sentinel)
          ? this.salaryFrom
          : salaryFrom as int?,
      onlySalary: onlySalary ?? this.onlySalary,
      negotiable: negotiable ?? this.negotiable,
      schedule:
          identical(schedule, _sentinel) ? this.schedule : schedule as String?,
      experience: identical(experience, _sentinel)
          ? this.experience
          : experience as String?,
      lat: identical(lat, _sentinel) ? this.lat : lat as double?,
      lng: identical(lng, _sentinel) ? this.lng : lng as double?,
      near: near ?? this.near,
      radiusKm:
          identical(radiusKm, _sentinel) ? this.radiusKm : radiusKm as double?,
      sort: identical(sort, _sentinel) ? this.sort : sort as String?,
      cursor: identical(cursor, _sentinel) ? this.cursor : cursor as String?,
      limit: identical(limit, _sentinel) ? this.limit : limit as int?,
    );
  }

  Map<String, String> toQueryParameters({bool includeGeo = true}) {
    final out = <String, String>{};
    final qText = q?.trim();
    if (qText != null && qText.isNotEmpty) out['q'] = qText;
    if (category != null && category!.isNotEmpty) out['category'] = category!;
    final cityText = city?.trim();
    if (cityText != null && cityText.isNotEmpty) out['city'] = cityText;
    final distText = district?.trim();
    if (distText != null && distText.isNotEmpty) out['district'] = distText;
    if (salaryFrom != null && salaryFrom! > 0) {
      out['salary_from'] = '$salaryFrom';
    }
    if (onlySalary) out['only_salary'] = 'true';
    if (negotiable) out['negotiable'] = 'true';
    if (schedule != null && schedule!.isNotEmpty) out['schedule'] = schedule!;
    if (experience != null && experience!.isNotEmpty) {
      out['experience'] = experience!;
    }
    if (includeGeo && lat != null && lng != null) {
      out['lat'] = '$lat';
      out['lng'] = '$lng';
    }
    if (near) out['near'] = 'true';
    if (radiusKm != null && radiusKm! > 0) out['radius_km'] = '$radiusKm';
    if (sort != null && sort!.isNotEmpty && sort != 'new') out['sort'] = sort!;
    if (cursor != null && cursor!.isNotEmpty && cursor != '0') {
      out['cursor'] = cursor!;
    }
    if (limit != null && limit! > 0) out['limit'] = '$limit';
    return out;
  }

  factory JobsSearch.fromQueryParameters(Map<String, String> params) {
    final q = params['q']?.trim();
    final cat = params['category']?.trim();
    final city = params['city']?.trim();
    final district = params['district']?.trim();
    final salary = int.tryParse(params['salary_from'] ?? '');
    final schedule = params['schedule']?.trim();
    final exp = params['experience']?.trim();
    final sort = params['sort']?.trim();
    return JobsSearch(
      q: (q != null && q.isNotEmpty)
          ? (q.length > 80 ? q.substring(0, 80) : q)
          : null,
      category:
          (cat != null && jobCategories.contains(cat)) ? cat : null,
      city: (city != null && city.isNotEmpty)
          ? (city.length > 64 ? city.substring(0, 64) : city)
          : null,
      district: (district != null && district.isNotEmpty)
          ? (district.length > 64 ? district.substring(0, 64) : district)
          : null,
      salaryFrom: (salary != null && salary > 0) ? salary : null,
      onlySalary: params['only_salary'] == '1' ||
          params['only_salary'] == 'true',
      negotiable:
          params['negotiable'] == '1' || params['negotiable'] == 'true',
      schedule: (schedule != null && jobSchedules.contains(schedule))
          ? schedule
          : null,
      experience:
          (exp != null && jobExperiences.contains(exp)) ? exp : null,
      near: params['near'] == '1' || params['near'] == 'true',
      sort: (sort != null && jobSorts.contains(sort)) ? sort : null,
    );
  }

  String toRouteQuery() {
    final p = <String, String>{};
    if (q != null && q!.trim().isNotEmpty) p['q'] = q!.trim();
    if (category != null && category!.isNotEmpty) p['category'] = category!;
    if (city != null && city!.trim().isNotEmpty) p['city'] = city!.trim();
    if (district != null && district!.trim().isNotEmpty) {
      p['district'] = district!.trim();
    }
    if (salaryFrom != null && salaryFrom! > 0) p['salary_from'] = '$salaryFrom';
    if (onlySalary) p['only_salary'] = '1';
    if (negotiable) p['negotiable'] = '1';
    if (schedule != null && schedule!.isNotEmpty) p['schedule'] = schedule!;
    if (experience != null && experience!.isNotEmpty) {
      p['experience'] = experience!;
    }
    if (near) p['near'] = '1';
    if (sort != null && sort!.isNotEmpty && sort != 'new') p['sort'] = sort!;
    if (p.isEmpty) return '';
    return '?${Uri(queryParameters: p).query}';
  }
}

class FitRow {
  const FitRow({required this.key, required this.text, this.ok});

  final String key;
  final bool? ok;
  final String text;

  factory FitRow.fromJson(Map<String, dynamic> json) {
    final rawOk = json['ok'];
    return FitRow(
      key: asString(json['key']),
      ok: rawOk is bool ? rawOk : null,
      text: asString(json['text']),
    );
  }
}

class JobVacancy {
  const JobVacancy({
    required this.id,
    required this.storeId,
    required this.category,
    required this.title,
    required this.salaryKind,
    required this.salaryText,
    required this.company,
    this.salaryFrom,
    this.salaryTo,
    this.schedule,
    this.scheduleNote,
    this.hoursText,
    this.employment,
    this.perks = const [],
    this.duties = const [],
    this.reqExperience,
    this.reqAgeMin,
    this.reqAgeMax,
    this.reqLanguages = const [],
    this.reqDocuments,
    this.requirementsText = '',
    this.city,
    this.district,
    this.address,
    this.lat,
    this.lng,
    this.showPhone = false,
    this.callFrom,
    this.callTo,
    this.places = 1,
    this.status = 'active',
    this.publishedAt,
    this.expiresAt,
    this.closed = false,
    this.hasPhone = false,
    this.fit = const [],
    this.applied = false,
    this.applicationId,
    this.applicationStatus,
    this.favorite = false,
    this.threadId,
    this.distanceKm,
  });

  final int id;
  final int storeId;
  final String category;
  final String title;
  final String salaryKind;
  final double? salaryFrom;
  final double? salaryTo;
  final String salaryText;
  final String? schedule;
  final String? scheduleNote;
  final String? hoursText;
  final String? employment;
  final List<String> perks;
  final List<String> duties;
  final String? reqExperience;
  final int? reqAgeMin;
  final int? reqAgeMax;
  final List<String> reqLanguages;
  final String? reqDocuments;
  final String requirementsText;
  final String? city;
  final String? district;
  final String? address;
  final double? lat;
  final double? lng;
  final bool showPhone;
  final String? callFrom;
  final String? callTo;
  final int places;
  final String status;
  final String? publishedAt;
  final String? expiresAt;
  final JobCompanyBrief company;
  final bool closed;
  final bool hasPhone;
  final List<FitRow> fit;
  final bool applied;
  final int? applicationId;
  final String? applicationStatus;
  final bool favorite;
  final int? threadId;
  final double? distanceKm;

  JobVacancy copyWith({
    bool? favorite,
    bool? hasPhone,
    int? threadId,
    bool? applied,
    String? applicationStatus,
  }) {
    return JobVacancy(
      id: id,
      storeId: storeId,
      category: category,
      title: title,
      salaryKind: salaryKind,
      salaryFrom: salaryFrom,
      salaryTo: salaryTo,
      salaryText: salaryText,
      schedule: schedule,
      scheduleNote: scheduleNote,
      hoursText: hoursText,
      employment: employment,
      perks: perks,
      duties: duties,
      reqExperience: reqExperience,
      reqAgeMin: reqAgeMin,
      reqAgeMax: reqAgeMax,
      reqLanguages: reqLanguages,
      reqDocuments: reqDocuments,
      requirementsText: requirementsText,
      city: city,
      district: district,
      address: address,
      lat: lat,
      lng: lng,
      showPhone: showPhone,
      callFrom: callFrom,
      callTo: callTo,
      places: places,
      status: status,
      publishedAt: publishedAt,
      expiresAt: expiresAt,
      company: company,
      closed: closed,
      hasPhone: hasPhone ?? this.hasPhone,
      fit: fit,
      applied: applied ?? this.applied,
      applicationId: applicationId,
      applicationStatus: applicationStatus ?? this.applicationStatus,
      favorite: favorite ?? this.favorite,
      threadId: threadId ?? this.threadId,
      distanceKm: distanceKm,
    );
  }

  factory JobVacancy.fromJson(Map<String, dynamic> json) {
    final fitRaw = json['fit'];
    return JobVacancy(
      id: asInt(json['id']),
      storeId: asInt(json['store_id']),
      category: _strOr(json['category'], 'other'),
      title: asString(json['title']),
      salaryKind: _strOr(json['salary_kind'], 'negotiable'),
      salaryFrom: _doubleOrNull(json['salary_from']),
      salaryTo: _doubleOrNull(json['salary_to']),
      salaryText: asString(json['salary_text']),
      schedule: asStringOrNull(json['schedule']),
      scheduleNote: asStringOrNull(json['schedule_note']),
      hoursText: asStringOrNull(json['hours_text']),
      employment: asStringOrNull(json['employment']),
      perks: _stringList(json['perks']),
      duties: _stringList(json['duties']),
      reqExperience: asStringOrNull(json['req_experience']),
      reqAgeMin: asIntOrNull(json['req_age_min']),
      reqAgeMax: asIntOrNull(json['req_age_max']),
      reqLanguages: _stringList(json['req_languages']),
      reqDocuments: asStringOrNull(json['req_documents']),
      requirementsText: asString(json['requirements_text']),
      city: asStringOrNull(json['city']),
      district: asStringOrNull(json['district']),
      address: asStringOrNull(json['address']),
      lat: _doubleOrNull(json['lat']),
      lng: _doubleOrNull(json['lng']),
      showPhone: json['show_phone'] == true,
      callFrom: asStringOrNull(json['call_from']),
      callTo: asStringOrNull(json['call_to']),
      places: _intOr(json['places'], 1),
      status: _strOr(json['status'], 'active'),
      publishedAt: asStringOrNull(json['published_at']),
      expiresAt: asStringOrNull(json['expires_at']),
      company: JobCompanyBrief.fromJson(asMap(json['company'])),
      closed: json['closed'] == true,
      hasPhone: json['has_phone'] == true,
      fit: fitRaw is List
          ? [for (final row in fitRaw) FitRow.fromJson(asMap(row))]
          : const [],
      applied: json['applied'] == true,
      applicationId: asIntOrNull(json['application_id']),
      applicationStatus: asStringOrNull(json['application_status']),
      favorite: json['favorite'] == true,
      threadId: asIntOrNull(json['thread_id']),
      distanceKm: _doubleOrNull(json['distance_km']),
    );
  }
}

class JobPhone {
  const JobPhone({
    required this.phone,
    this.callFrom,
    this.callTo,
    this.inHours = true,
  });

  final String phone;
  final String? callFrom;
  final String? callTo;
  final bool inHours;

  factory JobPhone.fromJson(Map<String, dynamic> json) {
    return JobPhone(
      phone: asString(json['phone']),
      callFrom: asStringOrNull(json['call_from']),
      callTo: asStringOrNull(json['call_to']),
      inHours: json['in_hours'] != false,
    );
  }
}

class JobCompanyDetails {
  const JobCompanyDetails({
    required this.storeId,
    required this.name,
    this.logo,
    this.verified = false,
    this.about = '',
    this.city,
  });

  final int storeId;
  final String name;
  final String? logo;
  final bool verified;
  final String about;
  final String? city;

  factory JobCompanyDetails.fromJson(Map<String, dynamic> json) {
    return JobCompanyDetails(
      storeId: asInt(json['store_id']),
      name: asString(json['name']),
      logo: asStringOrNull(json['logo']),
      verified: json['verified'] == true,
      about: asString(json['about']),
      city: asStringOrNull(json['city']),
    );
  }
}

class JobCompany {
  const JobCompany({required this.company, required this.vacancies});

  final JobCompanyDetails company;
  final List<JobItem> vacancies;

  factory JobCompany.fromJson(Map<String, dynamic> json) {
    final raw = json['vacancies'];
    return JobCompany(
      company: JobCompanyDetails.fromJson(asMap(json['company'])),
      vacancies: raw is List
          ? [for (final item in raw) JobItem.fromJson(asMap(item))]
          : const [],
    );
  }
}

class JobSubscription {
  const JobSubscription({required this.category, this.city});

  final String category;
  final String? city;

  Map<String, dynamic> toJson() => {
    'category': category,
    'city': (city == null || city!.trim().isEmpty) ? null : city!.trim(),
  };

  factory JobSubscription.fromJson(Map<String, dynamic> json) {
    return JobSubscription(
      category: _strOr(json['category'], 'other'),
      city: asStringOrNull(json['city']),
    );
  }
}

class JobRef {
  const JobRef({
    required this.vacancyId,
    required this.code,
    required this.atMs,
  });

  final int vacancyId;
  final String code;
  final int atMs;

  Map<String, dynamic> toJson() => {
    'vacancyId': vacancyId,
    'code': code,
    'at': atMs,
  };

  factory JobRef.fromJson(Map<String, dynamic> json) {
    return JobRef(
      vacancyId: asInt(json['vacancyId']),
      code: asString(json['code']),
      atMs: asInt(json['at']),
    );
  }
}

class JobFileRow {
  const JobFileRow({
    required this.id,
    required this.name,
    required this.kind,
    required this.mime,
    required this.size,
    required this.url,
    this.seconds,
  });

  final int id;
  final String name;
  final String kind;
  final String mime;
  final int size;
  final int? seconds;
  final String url;

  factory JobFileRow.fromJson(Map<String, dynamic> json) {
    return JobFileRow(
      id: asInt(json['id']),
      name: asString(json['name']),
      kind: asString(json['kind']),
      mime: asString(json['mime']),
      size: asInt(json['size']),
      seconds: asIntOrNull(json['seconds']),
      url: asString(json['url']),
    );
  }
}

class ResumeExperience {
  const ResumeExperience({
    this.company = '',
    this.position = '',
    this.from,
    this.to,
    this.current = false,
    this.description = '',
  });

  final String company;
  final String position;
  final String? from;
  final String? to;
  final bool current;
  final String description;

  ResumeExperience copyWith({
    String? company,
    String? position,
    String? from,
    bool clearFrom = false,
    String? to,
    bool clearTo = false,
    bool? current,
    String? description,
  }) {
    return ResumeExperience(
      company: company ?? this.company,
      position: position ?? this.position,
      from: clearFrom ? null : (from ?? this.from),
      to: clearTo ? null : (to ?? this.to),
      current: current ?? this.current,
      description: description ?? this.description,
    );
  }

  Map<String, dynamic> toJson() => {
    'company': company.trim(),
    'position': position.trim(),
    'from': (from == null || from!.trim().isEmpty) ? null : from!.trim(),
    'to': current || to == null || to!.trim().isEmpty ? null : to!.trim(),
    'current': current,
    'description': description.trim(),
  };

  factory ResumeExperience.fromJson(Map<String, dynamic> json) {
    return ResumeExperience(
      company: asString(json['company']),
      position: asString(json['position']),
      from: asStringOrNull(json['from']),
      to: asStringOrNull(json['to']),
      current: json['current'] == true,
      description: asString(json['description']),
    );
  }
}

class ResumeEducation {
  const ResumeEducation({
    this.place = '',
    this.specialty = '',
    this.year,
  });

  final String place;
  final String specialty;
  final int? year;

  ResumeEducation copyWith({
    String? place,
    String? specialty,
    int? year,
    bool clearYear = false,
  }) {
    return ResumeEducation(
      place: place ?? this.place,
      specialty: specialty ?? this.specialty,
      year: clearYear ? null : (year ?? this.year),
    );
  }

  Map<String, dynamic> toJson() => {
    'place': place.trim(),
    'specialty': specialty.trim(),
    'year': year,
  };

  factory ResumeEducation.fromJson(Map<String, dynamic> json) {
    return ResumeEducation(
      place: asString(json['place']),
      specialty: asString(json['specialty']),
      year: asIntOrNull(json['year']),
    );
  }
}

class JobResume {
  const JobResume({
    required this.exists,
    required this.name,
    required this.phone,
    this.birthDate,
    this.position,
    this.salary,
    this.city,
    this.about = '',
    this.experience = const [],
    this.education = const [],
    this.languages = const [],
    this.aiConsent = false,
    this.updatedAt,
    this.files = const [],
    this.photo,
    this.video,
  });

  final bool exists;
  final String name;
  final String phone;
  final String? birthDate;
  final String? position;
  final int? salary;
  final String? city;
  final String about;
  final List<ResumeExperience> experience;
  final List<ResumeEducation> education;
  final List<String> languages;
  final bool aiConsent;
  final String? updatedAt;
  final List<JobFileRow> files;
  final JobFileRow? photo;
  final JobFileRow? video;

  bool get isFilled =>
      (position != null && position!.trim().isNotEmpty) ||
      about.trim().isNotEmpty ||
      experience.isNotEmpty ||
      education.isNotEmpty ||
      languages.isNotEmpty;

  JobResume copyWith({
    bool? exists,
    List<JobFileRow>? files,
    JobFileRow? photo,
    bool clearPhoto = false,
    JobFileRow? video,
    bool clearVideo = false,
    bool? aiConsent,
  }) {
    return JobResume(
      exists: exists ?? this.exists,
      name: name,
      phone: phone,
      birthDate: birthDate,
      position: position,
      salary: salary,
      city: city,
      about: about,
      experience: experience,
      education: education,
      languages: languages,
      aiConsent: aiConsent ?? this.aiConsent,
      updatedAt: updatedAt,
      files: files ?? this.files,
      photo: clearPhoto ? null : (photo ?? this.photo),
      video: clearVideo ? null : (video ?? this.video),
    );
  }

  factory JobResume.fromJson(Map<String, dynamic> json) {
    final expRaw = json['experience'];
    final eduRaw = json['education'];
    final filesRaw = json['files'];
    return JobResume(
      exists: json['exists'] == true,
      name: asString(json['name']),
      phone: asString(json['phone']),
      birthDate: asStringOrNull(json['birth_date']),
      position: asStringOrNull(json['position']),
      salary: asIntOrNull(json['salary']),
      city: asStringOrNull(json['city']),
      about: asString(json['about']),
      experience: expRaw is List
          ? [for (final e in expRaw) ResumeExperience.fromJson(asMap(e))]
          : const [],
      education: eduRaw is List
          ? [for (final e in eduRaw) ResumeEducation.fromJson(asMap(e))]
          : const [],
      languages: _stringList(json['languages']),
      aiConsent: json['ai_consent'] == true,
      updatedAt: asStringOrNull(json['updated_at']),
      files: filesRaw is List
          ? [for (final f in filesRaw) JobFileRow.fromJson(asMap(f))]
          : const [],
      photo: json['photo'] is Map
          ? JobFileRow.fromJson(asMap(json['photo']))
          : null,
      video: json['video'] is Map
          ? JobFileRow.fromJson(asMap(json['video']))
          : null,
    );
  }
}

class ResumeIn {
  const ResumeIn({
    this.position,
    this.salary,
    this.city,
    this.about = '',
    this.experience = const [],
    this.education = const [],
    this.languages = const [],
  });

  final String? position;
  final int? salary;
  final String? city;
  final String about;
  final List<ResumeExperience> experience;
  final List<ResumeEducation> education;
  final List<String> languages;

  Map<String, dynamic> toJson() => {
    'position':
        (position == null || position!.trim().isEmpty) ? null : position!.trim(),
    'salary': salary,
    'city': (city == null || city!.trim().isEmpty) ? null : city!.trim(),
    'about': about.trim(),
    'experience': [for (final e in experience) e.toJson()],
    'education': [for (final e in education) e.toJson()],
    'languages': languages,
  };
}

class QuickResumeIn {
  const QuickResumeIn({
    required this.position,
    this.city,
    this.experience = const [],
    this.languages = const [],
    this.about = '',
  });

  final String position;
  final String? city;
  final List<String> experience;
  final List<String> languages;
  final String about;

  Map<String, dynamic> toJson() => {
    'position': position.trim(),
    'city': (city == null || city!.trim().isEmpty) ? null : city!.trim(),
    'experience': experience,
    'languages': languages,
    'about': about.trim(),
  };
}

class ResumeAiOut {
  const ResumeAiOut({required this.about, this.experience = const []});

  final String about;
  final List<String> experience;

  factory ResumeAiOut.fromJson(Map<String, dynamic> json) {
    final expRaw = json['experience'];
    final descriptions = <String>[];
    if (expRaw is List) {
      for (final item in expRaw) {
        if (item is Map) {
          descriptions.add(asString(item['description']));
        } else if (item is String) {
          descriptions.add(item);
        }
      }
    }
    return ResumeAiOut(
      about: asString(json['about']),
      experience: descriptions,
    );
  }
}

class ApplyIn {
  const ApplyIn({
    required this.fileIds,
    required this.withVideo,
    required this.consent,
    this.cover,
    this.consentVersion = jobsConsentVersion,
  });

  final List<int> fileIds;
  final bool withVideo;
  final String? cover;
  final bool consent;
  final String consentVersion;

  Map<String, dynamic> toJson() => {
    'file_ids': fileIds,
    'with_video': withVideo,
    'cover': (cover == null || cover!.trim().isEmpty) ? null : cover!.trim(),
    'consent': consent,
    'consent_version': consentVersion,
  };
}

class ApplyOut {
  const ApplyOut({
    required this.id,
    required this.status,
    required this.vacancyId,
    required this.attempt,
  });

  final int id;
  final String status;
  final int vacancyId;
  final int attempt;

  factory ApplyOut.fromJson(Map<String, dynamic> json) {
    return ApplyOut(
      id: asInt(json['id']),
      status: _strOr(json['status'], 'sent'),
      vacancyId: asInt(json['vacancy_id']),
      attempt: _intOr(json['attempt'], 1),
    );
  }
}

class JobInterview {
  const JobInterview({
    required this.at,
    required this.date,
    required this.time,
    this.address,
    this.confirmed = false,
  });

  final String at;
  final String date;
  final String time;
  final String? address;
  final bool confirmed;

  factory JobInterview.fromJson(Map<String, dynamic> json) {
    return JobInterview(
      at: asString(json['at']),
      date: asString(json['date']),
      time: asString(json['time']),
      address: asStringOrNull(json['address']),
      confirmed: json['confirmed'] == true,
    );
  }
}

class JobApplication {
  const JobApplication({
    required this.id,
    required this.vacancyId,
    required this.title,
    required this.status,
    required this.statusAt,
    required this.createdAt,
    required this.attempt,
    required this.company,
    required this.salaryText,
    this.interview,
    this.rejectText,
    this.canWithdraw = false,
    this.canReapply = false,
  });

  final int id;
  final int vacancyId;
  final String title;
  final String status;
  final String statusAt;
  final String createdAt;
  final int attempt;
  final JobCompanyBrief company;
  final String salaryText;
  final JobInterview? interview;
  final String? rejectText;
  final bool canWithdraw;
  final bool canReapply;

  factory JobApplication.fromJson(Map<String, dynamic> json) {
    return JobApplication(
      id: asInt(json['id']),
      vacancyId: asInt(json['vacancy_id']),
      title: asString(json['title']),
      status: _strOr(json['status'], 'sent'),
      statusAt: asString(json['status_at']),
      createdAt: asString(json['created_at']),
      attempt: _intOr(json['attempt'], 1),
      company: JobCompanyBrief.fromJson(asMap(json['company'])),
      salaryText: asString(json['salary_text']),
      interview: json['interview'] is Map
          ? JobInterview.fromJson(asMap(json['interview']))
          : null,
      rejectText: asStringOrNull(json['reject_text']),
      canWithdraw: json['can_withdraw'] == true,
      canReapply: json['can_reapply'] == true,
    );
  }
}

class JobChatFile {
  const JobChatFile({
    required this.id,
    required this.name,
    required this.kind,
    required this.mime,
    required this.size,
    required this.url,
    this.seconds,
  });

  final int id;
  final String name;
  final String kind;
  final String mime;
  final int size;
  final int? seconds;
  final String url;

  factory JobChatFile.fromJson(Map<String, dynamic> json) {
    return JobChatFile(
      id: asInt(json['id']),
      name: asString(json['name']),
      kind: asString(json['kind']),
      mime: asString(json['mime']),
      size: asInt(json['size']),
      seconds: asIntOrNull(json['seconds']),
      url: asString(json['url']),
    );
  }
}

class JobChatMessage {
  const JobChatMessage({
    required this.id,
    required this.threadId,
    required this.side,
    required this.kind,
    required this.createdAt,
    this.text,
    this.file,
    this.deliveredAt,
    this.readAt,
  });

  final int id;
  final int threadId;
  final String side; // 'member' | 'staff'
  final String kind; // 'text' | 'photo' | 'file' | 'voice' | 'phone'
  final String? text;
  final JobChatFile? file;
  final String createdAt;
  final String? deliveredAt;
  final String? readAt;

  String get tickStatus {
    if (readAt != null && readAt!.isNotEmpty) return 'read';
    if (deliveredAt != null && deliveredAt!.isNotEmpty) return 'delivered';
    return 'sent';
  }

  factory JobChatMessage.fromJson(Map<String, dynamic> json) {
    return JobChatMessage(
      id: asInt(json['id']),
      threadId: asInt(json['thread_id']),
      side: _strOr(json['side'], 'member'),
      kind: _strOr(json['kind'], 'text'),
      text: asStringOrNull(json['text']),
      file: json['file'] is Map
          ? JobChatFile.fromJson(asMap(json['file']))
          : null,
      createdAt: asString(json['created_at']),
      deliveredAt: asStringOrNull(json['delivered_at']),
      readAt: asStringOrNull(json['read_at']),
    );
  }
}

class JobThread {
  const JobThread({
    required this.id,
    required this.vacancyId,
    required this.title,
    required this.company,
    this.lastText,
    this.lastAt,
    this.memberUnread = 0,
    this.staffReadAt,
    this.phoneShared = false,
    this.closed = false,
    this.blocked = false,
    this.blockedByMe = false,
  });

  final int id;
  final int vacancyId;
  final String title;
  final JobCompanyBrief company;
  final String? lastText;
  final String? lastAt;
  final int memberUnread;
  final String? staffReadAt;
  final bool phoneShared;
  final bool closed;
  final bool blocked;
  final bool blockedByMe;

  JobThread copyWith({
    bool? phoneShared,
    bool? blocked,
    bool? blockedByMe,
    int? memberUnread,
  }) {
    return JobThread(
      id: id,
      vacancyId: vacancyId,
      title: title,
      company: company,
      lastText: lastText,
      lastAt: lastAt,
      memberUnread: memberUnread ?? this.memberUnread,
      staffReadAt: staffReadAt,
      phoneShared: phoneShared ?? this.phoneShared,
      closed: closed,
      blocked: blocked ?? this.blocked,
      blockedByMe: blockedByMe ?? this.blockedByMe,
    );
  }

  factory JobThread.fromJson(Map<String, dynamic> json) {
    return JobThread(
      id: asInt(json['id']),
      vacancyId: asInt(json['vacancy_id']),
      title: asString(json['title']),
      company: JobCompanyBrief.fromJson(asMap(json['company'])),
      lastText: asStringOrNull(json['last_text']),
      lastAt: asStringOrNull(json['last_at']),
      memberUnread: asInt(json['member_unread']),
      staffReadAt: asStringOrNull(json['staff_read_at']),
      phoneShared: json['phone_shared'] == true,
      closed: json['closed'] == true,
      blocked: json['blocked'] == true,
      blockedByMe: json['blocked_by_me'] == true,
    );
  }
}

class JobChatPage {
  const JobChatPage({
    required this.thread,
    required this.items,
    required this.quick,
  });

  final JobThread thread;
  final List<JobChatMessage> items;
  final List<String> quick;

  factory JobChatPage.fromJson(Map<String, dynamic> json) {
    final itemsRaw = json['items'];
    return JobChatPage(
      thread: JobThread.fromJson(asMap(json['thread'])),
      items: itemsRaw is List
          ? [for (final m in itemsRaw) JobChatMessage.fromJson(asMap(m))]
          : const [],
      quick: _stringList(json['quick']),
    );
  }
}
