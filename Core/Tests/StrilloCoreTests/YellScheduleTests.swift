import Foundation
import Testing
@testable import StrilloCore

struct YellScheduleTests {
    let schedule = YellSchedule(calendar: rome)

    @Test func importantDeadlinesYellFiveTwoAndOneHourBefore() {
        let n = Note(title: "Club", due: at("2026-12-11 14:00"), isDeadline: true, isImportant: true)
        #expect(schedule.planned(for: n) == [at("2026-12-11 09:00"), at("2026-12-11 12:00"), at("2026-12-11 13:00")])
    }

    @Test func normalDeadlinesYellAnHourBeforeAndExactTimesOnTime() {
        #expect(schedule.planned(for: Note(title: "", due: at("2026-12-11 14:00"), isDeadline: true)) == [at("2026-12-11 13:00")])
        #expect(schedule.planned(for: Note(title: "", due: at("2026-12-11 14:00"))) == [at("2026-12-11 14:00")])
    }

    @Test func nightYellsMoveToTheEveningBefore() {
        let n = Note(title: "", due: at("2026-12-11 08:30"), isDeadline: true)  // 7:30 is asleep
        #expect(schedule.planned(for: n) == [at("2026-12-10 23:00")])
        // Quiet hours that start before midnight
        let early = YellSchedule(quiet: QuietHours(start: 23 * 60, end: 7 * 60), calendar: rome)
        #expect(early.planned(for: Note(title: "", due: at("2026-12-11 06:00"))) == [at("2026-12-10 22:00")])
        #expect(early.planned(for: Note(title: "", due: at("2026-12-10 23:30"))) == [at("2026-12-10 22:00")])
    }

    @Test func repeatsEveryTenMinutesAfterTheLastPlannedYell() {
        let n = Note(title: "", due: at("2026-12-11 14:00"), isDeadline: true, isImportant: true)
        #expect(schedule.next(for: n, after: at("2026-12-10 22:15")) == at("2026-12-11 09:00"))
        #expect(schedule.next(for: n, after: at("2026-12-11 09:00")) == at("2026-12-11 12:00"))
        #expect(schedule.next(for: n, after: at("2026-12-11 13:00")) == at("2026-12-11 13:10"))
        #expect(schedule.next(for: n, after: at("2026-12-11 18:00")) == at("2026-12-11 18:10"))
    }

    @Test func neverRepeatsAtNight() {
        let n = Note(title: "", due: at("2026-12-10 20:00"))
        #expect(schedule.next(for: n, after: at("2026-12-10 23:55")) == at("2026-12-11 08:00"))
        let early = YellSchedule(quiet: QuietHours(start: 23 * 60, end: 7 * 60), calendar: rome)
        #expect(early.next(for: n, after: at("2026-12-10 22:55")) == at("2026-12-11 07:00"))
    }

    @Test func snoozeHoldsEverythingElseBack() {
        var n = Note(title: "", due: at("2026-12-11 14:00"), isDeadline: true, isImportant: true)
        n.snoozedUntil = at("2026-12-11 13:30")
        #expect(schedule.next(for: n, after: at("2026-12-11 09:00")) == at("2026-12-11 13:30"))
        #expect(schedule.next(for: n, after: at("2026-12-11 13:30")) == at("2026-12-11 13:40"))
    }

    @Test func notesWithoutATimeNeverYell() {
        #expect(schedule.next(for: Note(title: "Milk"), after: at("2026-12-11 09:00")) == nil)
    }

    @Test func theNoteDueFirstInterrupts() {
        let club = Note(id: "club", title: "", due: at("2026-12-11 14:00"))
        let bill = Note(id: "bill", title: "", due: at("2026-12-11 11:00"))
        let idea = Note(id: "idea", title: "", due: at("2026-12-11 09:00"), isJustANote: true)
        let last = ["club": at("2026-12-10 22:00"), "bill": at("2026-12-10 22:00"), "idea": at("2026-12-10 22:00")]
        let all = [club, idea, bill]
        #expect(schedule.dueNow(all, at: at("2026-12-11 10:59"), lastHandled: last) == nil)
        #expect(schedule.dueNow(all, at: at("2026-12-11 14:00"), lastHandled: last)?.id == "bill")
        #expect(schedule.dueNow(all, at: at("2026-12-11 14:05"), lastHandled: last.merging(["bill": at("2026-12-11 14:00")]) { $1 })?.id == "club")
        // A yell missed before midnight waits for the morning.
        #expect(schedule.dueNow(all, at: at("2026-12-12 02:00"), lastHandled: last) == nil)
    }

    @Test func urgencyFollowsTheTimeLeft() {
        let n = Note(title: "", due: at("2026-12-11 14:00"))
        #expect(n.urgency(at: at("2026-12-10 13:00")) == .calm)
        #expect(n.urgency(at: at("2026-12-10 22:00")) == .today)
        #expect(n.urgency(at: at("2026-12-11 12:00")) == .soon)
        #expect(n.urgency(at: at("2026-12-11 13:40")) == .urgent)
        #expect(n.urgency(at: at("2026-12-12 09:00")) == .urgent)
    }
}
