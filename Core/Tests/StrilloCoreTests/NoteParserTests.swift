import Foundation
import Testing
@testable import StrilloCore

let rome: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/Rome")!
    return c
}()

/// "2026-12-11 14:00" in Rome.
func at(_ s: String) -> Date {
    let f = DateFormatter()
    f.calendar = rome
    f.timeZone = rome.timeZone
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd HH:mm"
    return f.date(from: s)!
}

struct NoteParserTests {
    static let now = at("2026-12-10 22:15")  // a Thursday

    struct Case: Sendable {
        let text: String, title: String, due: String?, deadline: Bool, important: Bool
        init(_ text: String, _ title: String, _ due: String? = nil, deadline: Bool = false, important: Bool = false) {
            (self.text, self.title, self.due, self.deadline, self.important) = (text, title, due, deadline, important)
        }
    }

    @Test(arguments: [
        Case("scrivere a club entro domani alle 2. Molto importante.", "Scrivere a club", "2026-12-11 14:00", deadline: true, important: true),
        Case("Scrivere a club, entro domani alle 2, molto importante", "Scrivere a club", "2026-12-11 14:00", deadline: true, important: true),
        Case("chiamare la segreteria venerdì mattina", "Chiamare la segreteria", "2026-12-11 09:00"),
        Case("comprare il latte", "Comprare il latte"),
        Case("consegnare la relazione di chimica entro il 18 alle 23:59, importantissimo", "Consegnare la relazione di chimica", "2026-12-18 23:59", deadline: true, important: true),
        Case("ricordami fra un'ora di spegnere il forno", "Spegnere il forno", "2026-12-10 23:15"),
        Case("spegnere il forno tra mezz’ora", "Spegnere il forno", "2026-12-10 22:45"),
        Case("domani alle 9 dentista", "Dentista", "2026-12-11 09:00"),
        Case("domani alle 8 di sera cena da Marta", "Cena da Marta", "2026-12-11 20:00"),
        Case("lunedì alle 3 e mezza riunione", "Riunione", "2026-12-14 15:30"),
        Case("entro lunedì finire il video", "Finire il video", "2026-12-14 18:00", deadline: true),
        Case("giovedì portare il libro", "Portare il libro", "2026-12-17 09:00"),
        Case("pagare la bolletta entro il 3 gennaio", "Pagare la bolletta", "2027-01-03 18:00", deadline: true),
        Case("il 9 comprare i biglietti", "Comprare i biglietti", "2027-01-09 09:00"),
        Case("prendere la medicina a mezzogiorno", "Prendere la medicina", "2026-12-11 12:00"),
        Case("chiamare papà all'una", "Chiamare papà", "2026-12-11 13:00"),
        Case("pay the Aruba invoice by Monday, not urgent", "Pay the Aruba invoice", "2026-12-14 18:00", deadline: true),
        Case("call the bank tomorrow at 9am, important", "Call the bank", "2026-12-11 09:00", important: true),
        Case("Remind me to email Sam by 5 tomorrow", "Email Sam", "2026-12-11 17:00", deadline: true),
        Case("dentist on December 18th at 10:30", "Dentist", "2026-12-18 10:30"),
        Case("water the plants in 20 minutes", "Water the plants", "2026-12-10 22:35"),
        Case("I need to renew my passport in 2 weeks", "Renew my passport", "2026-12-24 09:00"),
        Case("at 8 take out the trash", "Take out the trash", "2026-12-11 08:00"),
        Case("gym tomorrow evening", "Gym", "2026-12-11 20:00"),
        // Words that look like dates or importance but aren't
        Case("send the important documents to Anna", "Send the important documents to Anna"),
        Case("leggere il capitolo 18", "Leggere il capitolo 18"),
        Case("guardare Sabatomania", "Guardare Sabatomania"),
        Case("comprare 2 bottiglie d'acqua", "Comprare 2 bottiglie d'acqua"),
        Case("read the book by Umberto Eco", "Read the book by Umberto Eco"),
        Case("domani", "Domani", "2026-12-11 09:00"),
    ])
    func reads(_ c: Case) {
        let p = NoteParser(calendar: rome).parse(c.text, now: Self.now)
        #expect(p == ParsedNote(title: c.title, due: c.due.map(at), isDeadline: c.deadline, isImportant: c.important))
    }

    @Test func anHourThatHasPassedMeansThisEvening() {
        let p = NoteParser(calendar: rome)
        #expect(p.parse("chiamare Marta alle 9", now: at("2026-12-10 14:00")).due == at("2026-12-10 21:00"))
        #expect(p.parse("stasera alle 9 film", now: at("2026-12-10 14:00")).due == at("2026-12-10 21:00"))
        #expect(p.parse("chiamare Marta alle 15", now: at("2026-12-10 16:00")).due == at("2026-12-11 15:00"))
    }

    @Test func survivesOddInput() {
        let p = NoteParser(calendar: rome)
        for text in ["", "   ", "...", "alle 99", "il 45", "entro il 31 febbraio", "🍕 domani", String(repeating: "a ", count: 3000)] {
            _ = p.parse(text, now: Self.now)
        }
        #expect(p.parse("il 31 pagare", now: at("2026-11-10 10:00")).due == at("2026-12-31 09:00"))
        #expect(p.parse("29 febbraio festa", now: Self.now).due == at("2028-02-29 09:00"))
    }
}
