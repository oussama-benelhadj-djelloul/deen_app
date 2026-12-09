import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hudu_ui/hudu_ui.dart';

import 'adhkar_data.dart';

// Adhkar tab. Has its own navigator so pages opened from it keep the bottom
// nav bar visible, with the platform slide and swipe-back gesture.
// Flow: categories → chapters of a category → swipeable dhikr cards.
class AdhkarPage extends StatefulWidget {
  const AdhkarPage({super.key});

  @override
  State<AdhkarPage> createState() => _AdhkarPageState();
}

class _AdhkarPageState extends State<AdhkarPage> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    pendingAdhkarChapter.addListener(_openPending);
    // The tab may have been opened for a chapter already waiting
    WidgetsBinding.instance.addPostFrameCallback((_) => _openPending());
  }

  @override
  void dispose() {
    pendingAdhkarChapter.removeListener(_openPending);
    super.dispose();
  }

  // Opens the chapter of a tapped notification, on top of the categories
  Future<void> _openPending() async {
    final id = pendingAdhkarChapter.value;
    if (id == null) return;
    pendingAdhkarChapter.value = null;
    final chapter = await HisnAlMuslim.chapter(id);
    final navigator = _navigatorKey.currentState;
    if (chapter == null || navigator == null || !mounted) return;
    navigator.popUntil((route) => route.isFirst);
    navigator.push(
      CupertinoPageRoute(builder: (_) => _DhikrReaderView(chapter: chapter)),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Android back button pops inside the tab first
    return NavigatorPopHandler(
      onPopWithResult: (_) => _navigatorKey.currentState?.maybePop(),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Navigator(
          key: _navigatorKey,
          onGenerateRoute: (_) =>
              CupertinoPageRoute(builder: (_) => const _CategoriesView()),
        ),
      ),
    );
  }
}

const _searchHint = 'البحث';

void _openChapter(BuildContext context, DhikrChapter chapter) {
  Navigator.of(context).push(
    CupertinoPageRoute(builder: (_) => _DhikrReaderView(chapter: chapter)),
  );
}

// ─── Categories ─────────────────────────────────────────────────────────────

class _CategoriesView extends StatefulWidget {
  const _CategoriesView();

  @override
  State<_CategoriesView> createState() => _CategoriesViewState();
}

class _CategoriesViewState extends State<_CategoriesView> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<DhikrChapter>>(
      future: HisnAlMuslim.chapters(),
      builder: (context, snapshot) {
        final chapters = {
          for (final c in snapshot.data ?? const <DhikrChapter>[]) c.id: c,
        };
        final query = _query.trim();

        final List<Widget> cards;
        if (query.isEmpty) {
          cards = [
            for (final category in adhkarCategories)
              ListCard(
                title: category.title,
                subtitle: adhkarCountLabel(
                  category.chapterIds.fold(
                    0,
                    (sum, id) => sum + (chapters[id]?.adhkar.length ?? 0),
                  ),
                ),
                image: AssetImage(category.image),
                imageLabel: category.coverLabel,
                onTap: chapters.isEmpty
                    ? null
                    : () => Navigator.of(context).push(
                        CupertinoPageRoute(
                          builder: (_) => _ChaptersView(
                            title: category.title,
                            chapters: [
                              for (final id in category.chapterIds)
                                if (chapters[id] != null) chapters[id]!,
                            ],
                          ),
                        ),
                      ),
              ),
          ];
        } else {
          // While searching, show matching chapters from the whole book
          cards = [
            for (final chapter in chapters.values)
              if (chapter.title.contains(query)) _ChapterCard(chapter: chapter),
          ];
        }

        return ListScaffold(
          title: 'أذكار',
          onSearch: (value) => setState(() => _query = value),
          searchHint: _searchHint,
          cards: cards,
        );
      },
    );
  }
}

// ─── Chapters of a category ─────────────────────────────────────────────────

class _ChaptersView extends StatefulWidget {
  final String title;
  final List<DhikrChapter> chapters;

  const _ChaptersView({required this.title, required this.chapters});

  @override
  State<_ChaptersView> createState() => _ChaptersViewState();
}

class _ChaptersViewState extends State<_ChaptersView> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim();
    return ListScaffold(
      title: widget.title,
      showBack: true,
      onSearch: (value) => setState(() => _query = value),
      searchHint: _searchHint,
      cards: [
        for (final chapter in widget.chapters)
          if (chapter.title.contains(query)) _ChapterCard(chapter: chapter),
      ],
    );
  }
}

class _ChapterCard extends StatelessWidget {
  final DhikrChapter chapter;
  const _ChapterCard({required this.chapter});

  @override
  Widget build(BuildContext context) {
    return ListCard(
      title: chapter.title,
      subtitle: adhkarCountLabel(chapter.adhkar.length),
      onTap: () => _openChapter(context, chapter),
    );
  }
}

// ─── Dhikr reader ───────────────────────────────────────────────────────────

// Swipe through the adhkar of a chapter. Tapping a card counts one
// repetition; once all repetitions are done it moves to the next card.
class _DhikrReaderView extends StatefulWidget {
  final DhikrChapter chapter;
  const _DhikrReaderView({required this.chapter});

  @override
  State<_DhikrReaderView> createState() => _DhikrReaderViewState();
}

class _DhikrReaderViewState extends State<_DhikrReaderView> {
  final _pageController = PageController();
  late final List<int> _remaining = [
    for (final d in widget.chapter.adhkar) d.repeat,
  ];

  List<Dhikr> get _adhkar => widget.chapter.adhkar;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _count(int index) {
    if (_remaining[index] == 0) return;
    HapticFeedback.lightImpact();
    setState(() => _remaining[index]--);
    if (_remaining[index] == 0 && index < _adhkar.length - 1) {
      Future.delayed(const Duration(milliseconds: 350), () {
        if (!mounted) return;
        _pageController.nextPage(
          duration: kTabTransitionDuration,
          curve: kTabTransitionCurve,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.background,
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: PageHeader(title: widget.chapter.title, showBack: true),
            ),
            const SizedBox(height: 24),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _adhkar.length,
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _DhikrCard(
                    dhikr: _adhkar[index],
                    remaining: _remaining[index],
                    position: index + 1,
                    total: _adhkar.length,
                    onTap: () => _count(index),
                  ),
                ),
              ),
            ),
            SizedBox(height: 16 + MediaQuery.paddingOf(context).bottom),
          ],
        ),
      ),
    );
  }
}

class _DhikrCard extends StatelessWidget {
  final Dhikr dhikr;
  final int remaining;
  final int position;
  final int total;
  final VoidCallback onTap;

  const _DhikrCard({
    required this.dhikr,
    required this.remaining,
    required this.position,
    required this.total,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final done = remaining == 0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
        decoration: BoxDecoration(
          color: AppColors.zinc100,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Text(dhikr.text, style: AppTextStyles.readerBody),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(
                    done ? 'تم ✓' : repeatLabel(remaining),
                    key: ValueKey(remaining),
                    style: AppTextStyles.readerMeta,
                  ),
                ),
                const Spacer(),
                Text('$total/$position', style: AppTextStyles.readerMeta),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
