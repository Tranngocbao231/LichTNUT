import CryptoKit
import XCTest
@testable import TNUTCore

final class PortalTests: XCTestCase {
    private func json(_ text: String) throws -> JSONObject {
        let object = try JSONSerialization.jsonObject(with: Data(text.utf8))
        return try XCTUnwrap(object as? JSONObject)
    }

    private func at(_ day: String, _ time: String) throws -> Date {
        VN.date(try XCTUnwrap(VN.day(day)), minutes: try XCTUnwrap(VN.minutes(time)))
    }

    func testDatesAndTimes() throws {
        XCTAssertEqual(VN.day("22/12/2026"), VN.day("2026-12-22T00:00:00"))
        XCTAssertNil(VN.day(""))
        XCTAssertNil(VN.day("0001-01-01T00:00:00"))
        XCTAssertEqual(VN.minutes("07:30"), 450)
        XCTAssertEqual(VN.minutes("13g05"), 785)
        XCTAssertNil(VN.minutes("--"))
        XCTAssertEqual(VN.weekday(try at("22/12/2026", "08:00")), "Thứ 3")
        XCTAssertEqual(VN.startOfWeek(try at("27/12/2026", "23:00")), VN.day("21/12/2026"))
    }

    func testClasses() throws {
        let data = try json("""
        {"ds_tiet_trong_ngay":[
          {"tiet":1,"gio_bat_dau":"07:00","gio_ket_thuc":"07:50"},
          {"tiet":2,"gio_bat_dau":"07:55","gio_ket_thuc":"08:45"},
          {"tiet":3,"gio_bat_dau":"08:50","gio_ket_thuc":"09:40"}],
         "ds_tuan_tkb":[{"ds_thoi_khoa_bieu":[
          {"ngay_hoc":"2026-12-23T00:00:00","tiet_bat_dau":"2","so_tiet":2,"ma_mon":"B","ten_mon":"Lý","ma_phong":"A2","is_nghi_day":true},
          {"ngay_hoc":"2026-12-22T00:00:00","tiet_bat_dau":1,"so_tiet":3,"ma_mon":"A","ten_mon":"Toán","ma_phong":"A1","is_nghi_day":false},
          {"ngay_hoc":"2026-12-22T00:00:00","tiet_bat_dau":1,"so_tiet":3,"ma_mon":"A","ten_mon":"Toán","ma_phong":"A1"},
          {"ngay_hoc":"2026-12-24T00:00:00","tiet_bat_dau":9,"so_tiet":1,"ten_mon":null,"noi_dung":"Sinh hoạt"}]},
          {"ds_thoi_khoa_bieu":null}]}
        """)
        let classes = PortalParser.classes(data)
        XCTAssertEqual(classes.map(\.subject), ["Toán", "Lý", "Sinh hoạt"])
        XCTAssertEqual(classes[0].timeText, "07:00–09:40")
        XCTAssertEqual(classes[0].start, try at("22/12/2026", "07:00"))
        XCTAssertTrue(classes[1].isCancelled)
        XCTAssertEqual(classes[2].timeText, "Tiết 9")
    }

    func testExams() throws {
        let data = try json("""
        {"ds_lich_thi":[
          {"ma_mon":"C","ten_mon":"Hoá","ngay_thi":"","gio_bat_dau":""},
          {"ma_mon":"A","ten_mon":"Toán","ngay_thi":"05/01/2027","gio_bat_dau":"07:30","so_phut":90,"ma_phong":"A1","so_bao_danh":12},
          {"ma_mon":"B","ten_mon":"Lý","ngay_thi":"04/01/2027","gio_bat_dau":""}]}
        """)
        let exams = PortalParser.exams(data, isMidterm: false)
        XCTAssertEqual(exams.map(\.subject), ["Lý", "Toán", "Hoá"])
        XCTAssertEqual(exams[1].candidateNumber, "12")
        XCTAssertEqual(exams[1].end, try at("05/01/2027", "09:00"))
        XCTAssertNil(exams[2].start)

        let snapshot = Snapshot(studentName: "", updatedAt: Date(), classes: [], exams: exams, warning: nil)
        XCTAssertEqual(snapshot.upcomingExams(from: try at("04/01/2027", "20:00")).map(\.subject), ["Lý", "Toán"])
        XCTAssertEqual(snapshot.upcomingExams(from: try at("05/01/2027", "09:01")), [])
        XCTAssertEqual(VN.countdown(to: try XCTUnwrap(exams[1].start), now: try at("22/12/2026", "23:00")), "Còn 14 ngày")
    }

    func testRelevantSemesters() throws {
        let data = try json("""
        {"ds_hoc_ky":[
          {"hoc_ky":20262,"ten_hoc_ky":"HK2","ngay_bat_dau_hk":"11/01/2027","ngay_ket_thuc_hk":"30/05/2027"},
          {"hoc_ky":20261,"ten_hoc_ky":"HK1","ngay_bat_dau_hk":"17/08/2026","ngay_ket_thuc_hk":"10/01/2027"},
          {"hoc_ky":20252,"ten_hoc_ky":"HK2 cũ","ngay_bat_dau_hk":"12/01/2026","ngay_ket_thuc_hk":"31/05/2026"}]}
        """)
        let all = PortalParser.semesters(data)
        XCTAssertEqual(PortalParser.relevantSemesters(all, now: try at("22/12/2026", "08:00")).map(\.key), ["20262", "20261"])
        XCTAssertEqual(PortalParser.relevantSemesters(all, now: try at("01/01/2030", "08:00")).map(\.key), ["20262"])
        XCTAssertNoThrow(try JSONSerialization.data(withJSONObject: ["hoc_ky": all[0].rawID]))
    }

    func testDisplayWeekMovesOnAfterLastClass() throws {
        func session(_ day: String) throws -> ClassSession {
            ClassSession(id: day, subject: "Toán", code: "", room: "", lecturer: "", group: "", firstPeriod: 1,
                         periodCount: 1, start: try at(day, "07:00"), end: try at(day, "07:50"),
                         hasExactTime: true, isCancelled: false, isMakeup: false)
        }
        let snapshot = Snapshot(studentName: "", updatedAt: Date(),
                                classes: [try session("22/12/2026"), try session("28/12/2026")], exams: [], warning: nil)
        XCTAssertEqual(snapshot.displayWeek(from: try at("22/12/2026", "06:00")), VN.day("21/12/2026"))
        XCTAssertEqual(snapshot.displayWeek(from: try at("22/12/2026", "08:00")), VN.day("28/12/2026"))
        XCTAssertEqual(snapshot.refreshDates(from: try at("22/12/2026", "06:00")).count, 4)
    }

    func testFormEncodingKeepsSpecialPasswordCharacters() {
        XCTAssertEqual(PortalClient.formEncode([("password", "a+b&c=%é")]), "password=a%2Bb%26c%3D%25%C3%A9")
    }

    func testSessionKeepsOldRefreshToken() throws {
        let first = try XCTUnwrap(PortalSession(json: ["access_token": "1", "refresh_token": "r", "FullName": "An"]))
        let second = try XCTUnwrap(PortalSession(json: ["access_token": "2"], previous: first))
        XCTAssertEqual(second.refreshToken, "r")
        XCTAssertEqual(second.displayName, "An")
        XCTAssertNil(PortalSession(json: ["access_token": NSNull()]))
    }

    func testReadsSignedEntitlements() {
        let plist = Data("""
        <?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>
        <key>com.apple.security.application-groups</key><array><string>group.vn.lichtnut.app.TEAM123</string></array>
        <key>keychain-access-groups</key><array><string>TEAM123.*</string></array></dict></plist>
        """.utf8)
        let magic: [UInt8] = [0xFA, 0xDE, 0x71, 0x71]
        let length = plist.count + 8
        let lengthBytes: [UInt8] = [0, 0, UInt8(length / 256), UInt8(length % 256)]
        var binary = Data("ma may".utf8)
        // Mồi nhử phía trước: đúng 4 byte đầu nhưng không phải plist.
        binary.append(contentsOf: magic)
        binary.append(contentsOf: [0, 0, 0, 9, 1] as [UInt8])
        binary.append(contentsOf: magic)
        binary.append(contentsOf: lengthBytes)
        binary.append(plist)
        // Mồi nhử phía sau: độ dài vượt quá file.
        binary.append(contentsOf: magic)
        binary.append(contentsOf: [0xFF, 0xFF, 0xFF, 0xFF] as [UInt8])
        XCTAssertEqual(SignedEntitlements.parse(binary), SignedEntitlements(
            appGroups: ["group.vn.lichtnut.app.TEAM123"], keychainGroups: ["TEAM123.*"]))
        XCTAssertNil(SignedEntitlements.parse(Data("khong co chu ky".utf8)))
    }

    func testRemindersFireTheEveningBefore() throws {
        func session(_ day: String, _ time: String, _ name: String, cancelled: Bool = false) throws -> ClassSession {
            let start = try at(day, time)
            return ClassSession(id: day + time, subject: name, code: "", room: "A1", lecturer: "", group: "", firstPeriod: 1,
                                periodCount: 1, start: start, end: start.addingTimeInterval(3000),
                                hasExactTime: true, isCancelled: cancelled, isMakeup: false)
        }
        let snapshot = Snapshot(studentName: "", updatedAt: Date(), classes: [
            try session("23/12/2026", "13:00", "Lý"),
            try session("23/12/2026", "07:00", "Toán"),
            try session("24/12/2026", "07:00", "Hoá", cancelled: true),
            try session("26/12/2026", "07:00", "Anh"),
        ], exams: [], warning: nil)

        let evening = snapshot.reminders(minutes: 20 * 60, now: try at("22/12/2026", "19:00"))
        XCTAssertEqual(evening.map(\.fireDate), [try at("22/12/2026", "20:00"), try at("25/12/2026", "20:00")])
        XCTAssertEqual(evening[0].title, "Ngày mai có 2 buổi học")
        XCTAssertEqual(evening[0].subtitle, "Thứ 4, 23/12")
        XCTAssertEqual(evening[0].body, "07:00 Toán · A1\n13:00 Lý · A1")
        // Đã qua giờ nhắc thì không nhắc bù cho ngày mai.
        XCTAssertEqual(snapshot.reminders(minutes: 20 * 60, now: try at("22/12/2026", "20:30")).count, 1)
        XCTAssertEqual(snapshot.reminders(minutes: 20 * 60, now: try at("22/12/2026", "19:00"), limit: 1).count, 1)
    }

    func testExamsAreRemindedTheEveningBefore() throws {
        let exams = PortalParser.exams(try json("""
        {"ds_lich_thi":[
          {"ma_mon":"A","ten_mon":"Toán","ngay_thi":"05/01/2027","gio_bat_dau":"07:30","ma_phong":"A1","so_bao_danh":12},
          {"ma_mon":"B","ten_mon":"Lý","ngay_thi":"07/01/2027","gio_bat_dau":"13:00"},
          {"ma_mon":"C","ten_mon":"Hoá","ngay_thi":"07/01/2027","gio_bat_dau":""},
          {"ma_mon":"D","ten_mon":"Anh","ngay_thi":""}]}
        """), isMidterm: false)
        let snapshot = Snapshot(studentName: "", updatedAt: Date(), classes: [], exams: exams, warning: nil)
        let reminders = snapshot.reminders(minutes: 20 * 60, now: try at("01/01/2027", "08:00"))
        XCTAssertEqual(reminders.map(\.title), ["Ngày mai thi Toán", "Ngày mai có 2 môn thi"])
        XCTAssertEqual(reminders[0].fireDate, try at("04/01/2027", "20:00"))
        XCTAssertEqual(reminders[0].body, "07:30 · Phòng A1 · SBD 12")
        XCTAssertEqual(reminders[1].body, "Hoá\n13:00 · Lý")
    }

    func testMonthsAndYears() throws {
        let last = try XCTUnwrap(VN.day("31/01/2027"))
        XCTAssertEqual(VN.addMonths(1, to: last), VN.day("28/02/2027"))
        XCTAssertEqual(VN.addMonths(-1, to: last), VN.day("31/12/2026"))
        XCTAssertEqual(VN.startOfMonth(last), VN.day("01/01/2027"))
        XCTAssertEqual(VN.weekdayIndex(try XCTUnwrap(VN.day("27/12/2026"))), 6)

        // 01/12/2026 là thứ 3, tháng có 31 ngày.
        let cells = SchedulePlan.monthCells(try XCTUnwrap(VN.day("27/12/2026")))
        XCTAssertEqual(cells.count, 35)
        XCTAssertNil(cells[0])
        XCTAssertEqual(cells[1], VN.day("01/12/2026"))
        XCTAssertEqual(cells[31], VN.day("31/12/2026"))
        XCTAssertNil(cells[32])
        // Tháng 8/2026 bắt đầu vào thứ 7 nên cần 6 hàng.
        XCTAssertEqual(SchedulePlan.monthCells(try XCTUnwrap(VN.day("10/08/2026"))).count, 42)
    }

    func testPlanPrefersFreshSemesters() throws {
        func session(_ id: String, _ day: String, cancelled: Bool = false) throws -> ClassSession {
            ClassSession(id: id, subject: "Toán", code: "", room: "", lecturer: "", group: "", firstPeriod: 1,
                         periodCount: 1, start: try at(day, "07:00"), end: try at(day, "07:50"),
                         hasExactTime: true, isCancelled: cancelled, isMakeup: false)
        }
        let snapshot = Snapshot(studentName: "", updatedAt: Date(), classes: [
            try session("mới", "22/12/2026"), try session("nghỉ", "23/12/2026", cancelled: true),
        ], exams: [], warning: nil, semesters: ["20261"], examSemesters: ["20261"])
        let archive = SemesterArchive(classes: [
            "20261": [try session("đã đổi phòng", "24/12/2026")],
            "20252": [try session("cũ", "02/03/2026"), try session("cũ 2", "02/03/2026")],
        ])
        let plan = SchedulePlan(snapshot: snapshot, archive: archive)
        XCTAssertEqual(plan.classes.map(\.id), ["cũ", "cũ 2", "mới", "nghỉ"])
        XCTAssertEqual(plan.classDays, Set([VN.day("02/03/2026"), VN.day("22/12/2026")].compactMap { $0 }))
        let totals = plan.totals(in: 2026)
        XCTAssertEqual([totals.sessions, totals.days, totals.exams], [3, 2, 0])
        XCTAssertEqual(plan.totals(in: 2027).sessions, 0)

        let copy = try JSONDecoder().decode(SemesterArchive.self, from: JSONEncoder().encode(archive))
        XCTAssertEqual(copy, archive)
        // Bản lịch lưu từ phiên bản trước chưa có mã học kỳ vẫn phải đọc được.
        let old = #"{"studentName":"An","updatedAt":0,"classes":[],"exams":[]}"#
        XCTAssertNil(try JSONDecoder().decode(Snapshot.self, from: Data(old.utf8)).semesters)
    }

    func testAppAndWidgetDeriveTheSameLinkKey() {
        let app = URL(fileURLWithPath: "/private/var/containers/Bundle/Application/ABC-123/LichTNUT.app")
        let widget = URL(fileURLWithPath: "/var/containers/Bundle/Application/ABC-123/LichTNUT.app/PlugIns/LichTNUTWidget.appex")
        let other = URL(fileURLWithPath: "/private/var/containers/Bundle/Application/XYZ-999/LichTNUT.app")
        XCTAssertNotNil(SnapshotLink.key(for: app))
        XCTAssertEqual(SnapshotLink.key(for: app), SnapshotLink.key(for: widget))
        XCTAssertNotEqual(SnapshotLink.key(for: app), SnapshotLink.key(for: other))
        XCTAssertNil(SnapshotLink.key(for: URL(fileURLWithPath: "/tmp/khac")))
    }

    func testLinkDeliversSnapshotOverLoopback() async throws {
        let key = SymmetricKey(size: .bits256)
        let sample = Snapshot.sample(now: try at("22/12/2026", "08:00"))
        let delivered = expectation(description: "widget báo đã nhận")
        let server = SnapshotServer(port: 47832, key: key) { delivered.fulfill() }
        server.publish(sample)
        server.start()
        try await Task.sleep(for: .milliseconds(500))

        let payload = await SnapshotLink.fetch(port: 47832, key: key, timeout: 5)
        XCTAssertEqual(payload, SnapshotLink.Payload(snapshot: sample))
        await fulfillment(of: [delivered], timeout: 5)

        // Sai khoá thì không đọc được, và không được tính là đã nhận.
        let stranger = await SnapshotLink.fetch(port: 47832, key: SymmetricKey(size: .bits256), timeout: 5)
        XCTAssertNil(stranger)

        // Mở lại cổng như khi ứng dụng quay lại màn hình.
        server.stop()
        server.start()
        try await Task.sleep(for: .milliseconds(1500))
        let otherServerKey = await SnapshotLink.fetch(port: 47832, key: SymmetricKey(size: .bits256), timeout: 5)
        XCTAssertNil(otherServerKey)

        server.stop()
        try await Task.sleep(for: .milliseconds(500))
        let closed = await SnapshotLink.fetch(port: 47832, key: key, timeout: 5)
        XCTAssertNil(closed)
    }

    func testSignedOutPayloadIsDifferentFromNoAnswer() {
        let key = SymmetricKey(size: .bits256)
        let sealed = SnapshotLink.seal(SnapshotLink.Payload(snapshot: nil), key: key)
        XCTAssertEqual(sealed.flatMap { SnapshotLink.open($0, key: key) }, SnapshotLink.Payload(snapshot: nil))
    }

    func testSnapshotRoundTrip() throws {
        let sample = Snapshot.sample(now: try at("22/12/2026", "08:00"))
        XCTAssertEqual(try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(sample)), sample)
    }
}
