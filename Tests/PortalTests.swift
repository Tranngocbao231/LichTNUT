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

    func testReadsRenamedAppGroup() {
        let profile = """
        rác<?xml version="1.0"?><plist version="1.0"><dict><key>Entitlements</key><dict>
        <key>com.apple.security.application-groups</key><array><string>group.a</string>
        <string>\(SnapshotStore.baseGroup).TEAM123</string></array></dict></dict></plist>rác
        """
        XCTAssertEqual(SnapshotStore.groups(inProvisioningProfile: Data(profile.utf8)),
                       ["\(SnapshotStore.baseGroup).TEAM123", "group.a"])
    }

    func testSnapshotRoundTrip() throws {
        let sample = Snapshot.sample(now: try at("22/12/2026", "08:00"))
        XCTAssertEqual(try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(sample)), sample)
    }
}
