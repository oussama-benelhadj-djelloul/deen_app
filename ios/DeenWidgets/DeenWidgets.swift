import SwiftUI
import WidgetKit

// Home screen widgets: next prayer, today's prayers and a dhikr.
// The Flutter app precomputes their data (lib/widget_sync.dart) into the
// shared App Group; these widgets only pick what to show for the time.

private let appGroupId = "group.com.example.deenApp"
private let dataKey = "deen_widget_data"

// MARK: - Data

struct PrayerTime {
  let name: String
  let date: Date
}

struct WidgetPayload {
  let location: String
  let prayers: [PrayerTime]
  // (start, label, text)
  let adhkar: [(Date, String, String)]

  static func load() -> WidgetPayload? {
    guard
      let raw = UserDefaults(suiteName: appGroupId)?.string(forKey: dataKey),
      let json = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any]
    else { return nil }

    func date(_ v: Any) -> Date {
      Date(timeIntervalSince1970: ((v as? NSNumber)?.doubleValue ?? 0) / 1000)
    }
    let prayers = (json["prayers"] as? [[Any]] ?? []).compactMap { e -> PrayerTime? in
      guard e.count == 2, let name = e[1] as? String else { return nil }
      return PrayerTime(name: name, date: date(e[0]))
    }
    let adhkar = (json["adhkar"] as? [[Any]] ?? []).compactMap { e -> (Date, String, String)? in
      guard e.count == 3, let label = e[1] as? String, let text = e[2] as? String else {
        return nil
      }
      return (date(e[0]), label, text)
    }
    return WidgetPayload(
      location: json["location"] as? String ?? "",
      prayers: prayers,
      adhkar: adhkar
    )
  }

  func next(after now: Date) -> PrayerTime? {
    prayers.first { $0.date > now }
  }

  func today(at now: Date) -> [PrayerTime] {
    let cal = Calendar.current
    return prayers.filter { cal.isDate($0.date, inSameDayAs: now) }
  }

  func dhikr(at now: Date) -> (String, String)? {
    adhkar.last { $0.0 <= now }.map { ($0.1, $0.2) }
  }
}

// 24-hour time without a leading zero on the hour, as in the app
func formatTime(_ date: Date) -> String {
  let c = Calendar.current.dateComponents([.hour, .minute], from: date)
  return "\(c.hour ?? 0):" + String(format: "%02d", c.minute ?? 0)
}

// Same wording as the app: "بعد ساعة و20 دقيقة"
func countdown(to target: Date, from now: Date) -> String {
  let totalMinutes = Int(ceil(target.timeIntervalSince(now) / 60))
  if totalMinutes <= 0 { return "حان الآن" }
  let hours = totalMinutes / 60
  let minutes = totalMinutes % 60
  func count(_ n: Int, _ one: String, _ two: String, _ few: String) -> String {
    if n == 1 { return one }
    if n == 2 { return two }
    if n <= 10 { return "\(n) \(few)" }
    return "\(n) \(one)"
  }
  var parts: [String] = []
  if hours > 0 { parts.append(count(hours, "ساعة", "ساعتين", "ساعات")) }
  if minutes > 0 { parts.append(count(minutes, "دقيقة", "دقيقتين", "دقائق")) }
  return "بعد " + parts.joined(separator: " و")
}

// MARK: - Style (same as the app: lib/design.dart)

struct Palette {
  let background: Color
  let foreground: Color
  let zinc100: Color
  let zinc400: Color
  let zinc500: Color
  let zinc600: Color
  let zinc700: Color

  init(dark: Bool) {
    background = Color(hex: dark ? 0x09090B : 0xFFFFFF)
    foreground = Color(hex: dark ? 0xFFFFFF : 0x000000)
    zinc100 = Color(hex: dark ? 0x18181B : 0xF4F4F5)
    zinc400 = Color(hex: dark ? 0x71717B : 0x9F9FA9)
    zinc500 = Color(hex: dark ? 0x9F9FA9 : 0x71717B)
    zinc600 = Color(hex: dark ? 0xD4D4D8 : 0x52525C)
    zinc700 = Color(hex: dark ? 0xE4E4E7 : 0x3F3F47)
  }
}

extension Color {
  init(hex: UInt32) {
    self.init(
      red: Double((hex >> 16) & 0xFF) / 255,
      green: Double((hex >> 8) & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255
    )
  }
}

enum Plex: String {
  case regular = "IBMPlexSansArabic-Regular"
  case medium = "IBMPlexSansArabic-Medium"
  case semiBold = "IBMPlexSansArabic-SemiBold"
  case bold = "IBMPlexSansArabic-Bold"

  func size(_ s: CGFloat) -> Font { .custom(rawValue, fixedSize: s) }
}

// MARK: - Timeline

struct Entry: TimelineEntry {
  let date: Date
  let payload: WidgetPayload?
}

struct Provider: TimelineProvider {
  func placeholder(in context: Context) -> Entry {
    Entry(date: Date(), payload: WidgetPayload.load())
  }

  func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
    completion(Entry(date: Date(), payload: WidgetPayload.load()))
  }

  // One entry per minute for the next two hours so the countdown stays
  // current; then WidgetKit asks for a new timeline.
  func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
    let payload = WidgetPayload.load()
    let now = Date()
    let start = Calendar.current.date(
      bySetting: .second, value: 0, of: now
    ) ?? now
    let first = start > now ? start.addingTimeInterval(-60) : start
    let entries = (0..<120).map { i in
      Entry(date: i == 0 ? now : first.addingTimeInterval(Double(i) * 60), payload: payload)
    }
    completion(Timeline(entries: entries, policy: .atEnd))
  }
}

// Shared container: app background, right-to-left
struct WidgetShell<Content: View>: View {
  @Environment(\.colorScheme) private var scheme
  @ViewBuilder let content: Content

  var body: some View {
    content
      .environment(\.layoutDirection, .rightToLeft)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .containerBackground(Palette(dark: scheme == .dark).background, for: .widget)
  }
}

private let emptyText = "افتح التطبيق واختر مدينتك"

// MARK: - Next prayer (small)

struct NextPrayerView: View {
  let entry: Entry
  // Widgets follow the phone's light / dark mode
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    let p = Palette(dark: scheme == .dark)
    let next = entry.payload?.next(after: entry.date)
    WidgetShell {
      VStack(alignment: .leading, spacing: 0) {
        Text("الصلاة القادمة").font(Plex.medium.size(13)).foregroundStyle(p.zinc400)
        Spacer(minLength: 0)
        if let next {
          Text(next.name).font(Plex.bold.size(28)).foregroundStyle(p.zinc700)
          Text(formatTime(next.date)).font(Plex.semiBold.size(18)).foregroundStyle(p.zinc600)
            .padding(.top, 2)
          Text(countdown(to: next.date, from: entry.date))
            .font(Plex.medium.size(13)).foregroundStyle(p.zinc500)
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.top, 2)
        } else {
          Text(emptyText).font(Plex.medium.size(13)).foregroundStyle(p.zinc500)
        }
      }
    }
  }
}

// MARK: - Today's prayers (medium)

struct TodayPrayersView: View {
  let entry: Entry
  // Widgets follow the phone's light / dark mode
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    let dark = scheme == .dark
    let p = Palette(dark: dark)
    let today = entry.payload?.today(at: entry.date) ?? []
    let next = entry.payload?.next(after: entry.date)
    WidgetShell {
      VStack(spacing: 6) {
        HStack {
          Text("مواقيت الصلاة").font(Plex.bold.size(16)).foregroundStyle(p.zinc600)
          Spacer(minLength: 12)
          Text(entry.payload?.location ?? emptyText)
            .font(Plex.regular.size(12)).foregroundStyle(p.zinc400).lineLimit(1)
        }
        .padding(.horizontal, 4)
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
          ForEach(0..<2, id: \.self) { row in
            GridRow {
              ForEach(0..<3, id: \.self) { col in
                cell(today.indices.contains(row * 3 + col) ? today[row * 3 + col] : nil, next, p)
              }
            }
          }
        }
      }
    }
  }

  @ViewBuilder
  private func cell(_ prayer: PrayerTime?, _ next: PrayerTime?, _ p: Palette) -> some View {
    let isNext = prayer != nil && prayer?.date == next?.date
    VStack(spacing: 2) {
      Text(prayer?.name ?? "").font(Plex.regular.size(13))
        .foregroundStyle(isNext ? p.zinc600 : p.zinc400)
      Text(prayer.map { formatTime($0.date) } ?? "").font(Plex.semiBold.size(16))
        .foregroundStyle(isNext ? p.foreground : p.zinc600)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(
      RoundedRectangle(cornerRadius: 12).fill(isNext ? p.zinc100 : Color.clear)
    )
  }
}

// MARK: - Dhikr (medium)

struct DhikrView: View {
  let entry: Entry
  // Widgets follow the phone's light / dark mode
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    let dark = scheme == .dark
    let p = Palette(dark: dark)
    let dhikr = entry.payload?.dhikr(at: entry.date)
    WidgetShell {
      VStack(alignment: .leading, spacing: 6) {
        if let dhikr {
          Text(dhikr.0).font(Plex.medium.size(13)).foregroundStyle(p.zinc400)
        }
        Spacer(minLength: 0)
        Text(dhikr?.1 ?? emptyText)
          .font(Plex.medium.size(16)).foregroundStyle(p.zinc700)
          .lineSpacing(6).lineLimit(4).minimumScaleFactor(0.85)
          .multilineTextAlignment(.leading)
        Spacer(minLength: 0)
      }
    }
  }
}

// MARK: - Widgets

struct NextPrayerWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "NextPrayerWidget", provider: Provider()) { NextPrayerView(entry: $0) }
      .configurationDisplayName("الصلاة القادمة")
      .description("الصلاة القادمة ووقتها والوقت المتبقي")
      .supportedFamilies([.systemSmall])
  }
}

struct TodayPrayersWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "TodayPrayersWidget", provider: Provider()) { TodayPrayersView(entry: $0) }
      .configurationDisplayName("مواقيت الصلاة")
      .description("مواقيت صلوات اليوم")
      .supportedFamilies([.systemMedium])
  }
}

struct DhikrWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "DhikrWidget", provider: Provider()) { DhikrView(entry: $0) }
      .configurationDisplayName("ذكر")
      .description("ذكر يتجدد حسب وقت اليوم")
      .supportedFamilies([.systemMedium])
  }
}

@main
struct DeenWidgets: WidgetBundle {
  var body: some Widget {
    NextPrayerWidget()
    TodayPrayersWidget()
    DhikrWidget()
  }
}
