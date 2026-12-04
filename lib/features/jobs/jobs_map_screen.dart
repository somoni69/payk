import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/locale_controller.dart';
import '../../core/i18n/strings.dart';
import '../../core/theme/payk_colors.dart';
import '../../core/widgets/states.dart';
import '../../data/api/api_exception.dart';
import '../../data/jobs/jobs_helpers.dart';
import '../../data/jobs/jobs_models.dart';
import '../../data/jobs/jobs_providers.dart';
import 'widgets/jobs_widgets.dart';

/// Вакансии на карте с теми же фильтрами; нажатие на метку открывает превью снизу.
class JobsMapScreen extends ConsumerStatefulWidget {
  const JobsMapScreen({super.key, this.initialSearch = const JobsSearch()});

  final JobsSearch initialSearch;

  @override
  ConsumerState<JobsMapScreen> createState() => _JobsMapScreenState();
}

class _JobsMapScreenState extends ConsumerState<JobsMapScreen> {
  List<JobItem>? _items;
  String? _error;
  int? _pickedId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _items = null;
      _error = null;
    });
    var params = widget.initialSearch.copyWith(limit: 50);
    if (params.near) {
      final loc = await requestUserLocation();
      if (!mounted) return;
      if (loc != null) {
        params = params.copyWith(lat: loc.lat, lng: loc.lng);
      } else {
        params = params.copyWith(
          near: false,
          sort: params.sort == 'distance' ? null : params.sort,
        );
      }
    }
    try {
      final page = await ref.read(jobsApiProvider).search(params);
      if (!mounted) return;
      setState(() => _items = page.items);
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = errorText(err));
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final points = [
      for (final item in _items ?? const <JobItem>[])
        if (item.lat != null && item.lng != null)
          JobsMapPoint(
            id: item.id,
            lat: item.lat!,
            lng: item.lng!,
            title: item.title,
          ),
    ];
    JobItem? pickedItem;
    if (_pickedId != null && _items != null) {
      for (final item in _items!) {
        if (item.id == _pickedId) {
          pickedItem = item;
          break;
        }
      }
    }

    return Scaffold(
      backgroundColor: PaykColors.canvas,
      appBar: buildJobsAppBar(
        context,
        title: tr(locale, 'jobs.mapTitle'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.list_rounded, size: 18),
            label: Text(
              tr(locale, 'jobs.mapList'),
              style: const TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      body: _error != null
          ? ErrorState(message: _error!, onRetry: _load)
          : _items == null
          ? const Padding(
              padding: EdgeInsets.all(16),
              child: SkeletonBox(height: 460, radius: 18),
            )
          : Stack(
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          border: Border.all(color: PaykColors.border),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: JobsMapView(
                          points: points,
                          selectedId: _pickedId,
                          onSelect: (id) => setState(() => _pickedId = id),
                        ),
                      ),
                    ),
                  ),
                ),
                if (points.isEmpty)
                  Positioned(
                    top: 16,
                    left: 28,
                    right: 28,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 12,
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.location_off_outlined,
                            size: 18,
                            color: PaykColors.textSecondary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tr(locale, 'jobs.mapNoPoints'),
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13.5,
                                color: PaykColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (pickedItem != null)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 24,
                    child: SafeArea(
                      top: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          JobCard(
                            item: pickedItem,
                            locale: locale,
                            onTap: () => context.push('/jobs/${pickedItem!.id}'),
                          ),
                          if (pickedItem.lat != null && pickedItem.lng != null) ...[
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.tonalIcon(
                                onPressed: () => launchExternalUrl(
                                  googleMapsUrl(
                                    pickedItem!.lat!,
                                    pickedItem.lng!,
                                  ),
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: PaykColors.primary,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                                label: Text(tr(locale, 'jobs.v.openMap')),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
