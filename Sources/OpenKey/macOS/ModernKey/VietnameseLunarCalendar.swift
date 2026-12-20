import Foundation

/// Civil lunar dates at UTC+7. Month 11 contains the winter solstice; in a 13-month
/// interval the first month without a principal solar term is intercalary.
/// New-moon series: Meeus, Astronomical Algorithms, chapter 49 (J2000 epoch).
/// Delta-T polynomials: https://eclipse.gsfc.nasa.gov/SEcat5/deltatpoly.html
/// This is an independent implementation of the astronomical formulae, without a third-party runtime.
enum VietnameseLunarCalendar {
    struct LunarDate: Equatable {
        let day: Int, month: Int, year: Int
        let leap: Bool
    }
    private static let zone = 7.0 / 24
    private static func sine(_ degrees: Double) -> Double { sin(degrees * .pi / 180) }
    private static func normalized(_ degrees: Double) -> Double { degrees - 360 * floor(degrees / 360) }
    private static func deltaT(_ year: Double) -> Double {
        if year < 1920 { let t = year - 1900; return -2.79 + 1.494119*t - 0.0598939*t*t + 0.0061966*pow(t, 3) - 0.000197*pow(t, 4) }
        if year < 1941 { let t = year - 1920; return 21.20 + 0.84493*t - 0.076100*t*t + 0.0020936*pow(t, 3) }
        if year < 1961 { let t = year - 1950; return 29.07 + 0.407*t - t*t/233 + pow(t, 3)/2547 }
        if year < 1986 { let t = year - 1975; return 45.45 + 1.067*t - t*t/260 - pow(t, 3)/718 }
        if year < 2005 { let t = year - 2000; return 63.86 + 0.3345*t - 0.060374*t*t + 0.0017275*pow(t, 3) + 0.000651814*pow(t, 4) + 0.00002373599*pow(t, 5) }
        if year < 2050 { let t = year - 2000; return 62.92 + 0.32217*t + 0.005589*t*t }
        return -20 + 32*pow((year - 1820)/100, 2) - 0.5628*(2150-year)
    }
    private static func newMoon(_ lunation: Int) -> Double {
        let k = Double(lunation), t = k / 1236.85
        let t2 = t*t, t3 = t2*t, t4 = t3*t
        let e = 1 - 0.002516*t - 0.0000074*t2
        let m = 2.5534 + 29.10535670*k - 0.0000014*t2 - 0.00000011*t3
        let p = 201.5643 + 385.81693528*k + 0.0107582*t2 + 0.00001238*t3 - 0.000000058*t4
        let f = 160.7108 + 390.67050284*k - 0.0016118*t2 - 0.00000227*t3 + 0.000000011*t4
        let omega = 124.7746 - 1.56375580*k + 0.0020672*t2 + 0.00000215*t3
        let periodic: [(Double, Double)] = [
            (-0.40720, p), (0.17241*e, m), (0.01608, 2*p), (0.01039, 2*f),
            (0.00739*e, p-m), (-0.00514*e, p+m), (0.00208*e*e, 2*m),
            (-0.00111, p-2*f), (-0.00057, p+2*f), (0.00056*e, 2*p+m),
            (-0.00042, 3*p), (0.00042*e, m+2*f), (0.00038*e, m-2*f),
            (-0.00024*e, 2*p-m), (-0.00017, omega), (-0.00007, p+2*m),
            (0.00004, 2*p-2*f), (0.00004, 3*m), (0.00003, p+m-2*f),
            (0.00003, 2*p+2*f), (-0.00003, p+m+2*f), (0.00003, p-m+2*f),
            (-0.00002, p-m-2*f), (-0.00002, 3*p+m), (0.00002, 4*p)]
        let planets: [(Double, Double)] = [
            (0.000325, 299.77+0.107408*k-0.009173*t2), (0.000165, 251.88+0.016321*k),
            (0.000164, 251.83+26.651886*k), (0.000126, 349.42+36.412478*k),
            (0.000110, 84.66+18.206239*k), (0.000062, 141.74+53.303771*k),
            (0.000060, 207.14+2.453732*k), (0.000056, 154.84+7.306860*k),
            (0.000047, 34.52+27.261239*k), (0.000042, 207.19+0.121824*k),
            (0.000040, 291.34+1.844379*k), (0.000037, 161.72+24.198154*k),
            (0.000035, 239.56+25.513099*k), (0.000023, 331.55+3.592518*k)]
        let correction = (periodic + planets).reduce(0.0) { $0 + $1.0*sine($1.1) }
        let tt = 2451550.09765 + 29.530588853*k + 0.0001337*t2 - 0.000000150*t3 + 0.00000000073*t4 + correction
        return tt - deltaT(2000 + k/12.3685)/86400
    }
    private static func moonDay(_ k: Int) -> Int { Int(floor(newMoon(k) + 0.5 + zone)) }
    private static func longitude(_ jd: Double) -> Double {
        let t = (jd - 2451545)/36525
        let mean = 280.46646 + 36000.76983*t + 0.0003032*t*t
        let anomaly = 357.52911 + 35999.05029*t - 0.0001537*t*t
        let center = (1.914602 - 0.004817*t - 0.000014*t*t)*sine(anomaly)
            + (0.019993 - 0.000101*t)*sine(2*anomaly) + 0.000289*sine(3*anomaly)
        return normalized(mean + center - 0.00569 - 0.00478*sine(125.04 - 1934.136*t))
    }
    private static func julian(_ year: Int, _ month: Int, _ day: Int) -> Int {
        let a = (14-month)/12, y = year+4800-a, m = month+12*a-3
        return day + (153*m+2)/5 + 365*y + y/4 - y/100 + y/400 - 32045
    }
    private static func month11(_ year: Int) -> Int {
        //Bisection avoids a fixed civil date assumption for the solstice.
        var low = Double(julian(year, 12, 18)), high = Double(julian(year, 12, 25))
        for _ in 0..<40 {
            let middle = (low+high)/2
            if longitude(middle) < 270 { low = middle } else { high = middle }
        }
        let solsticeDay = Int(floor((low+high)/2 + 0.5 + zone))
        var k = Int(floor((Double(solsticeDay)-2451550.09765)/29.530588853))
        while moonDay(k+1) <= solsticeDay { k += 1 }
        while moonDay(k) > solsticeDay { k -= 1 }
        return k
    }
    static func convert(day: Int, month: Int, year: Int) -> LunarDate? {
        guard (1900...2099).contains(year), (1...12).contains(month), (1...31).contains(day) else { return nil }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 7*3600)!
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day)),
              calendar.component(.month, from: date) == month, calendar.component(.day, from: date) == day else { return nil }
        let jd = julian(year, month, day)
        var anchorYear = year
        if jd < moonDay(month11(year)) { anchorYear -= 1 }
        let first = month11(anchorYear), next = month11(anchorYear+1)
        var k = first
        while moonDay(k+1) <= jd { k += 1 }
        var leapIndex: Int?
        if next-first == 13 {
            for n in 1..<13 {
                let start = Double(moonDay(first+n)) - 0.5 - zone
                let end = Double(moonDay(first+n+1)) - 0.5 - zone
                if Int(floor(longitude(start)/30)) == Int(floor(longitude(end)/30)) { leapIndex = n; break }
            }
        }
        let offset = k-first
        let number = offset + 11 - (leapIndex.map { offset >= $0 ? 1 : 0 } ?? 0)
        let lunarMonth = (number-1)%12+1
        let lunarYear = anchorYear + (number >= 13 ? 1 : 0)
        return LunarDate(day: jd-moonDay(k)+1, month: lunarMonth, year: lunarYear, leap: leapIndex == offset)
    }
    static func description(of date: Date) -> String? {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(secondsFromGMT: 7*3600)!
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        guard let lunar = convert(day: c.day!, month: c.month!, year: c.year!) else { return nil }
        let stems = ["Giáp", "Ất", "Bính", "Đinh", "Mậu", "Kỷ", "Canh", "Tân", "Nhâm", "Quý"]
        let branches = ["Tý", "Sửu", "Dần", "Mão", "Thìn", "Tỵ", "Ngọ", "Mùi", "Thân", "Dậu", "Tuất", "Hợi"]
        return "\(lunar.day)/\(lunar.month)\(lunar.leap ? " nhuận" : "")/\(lunar.year) (\(stems[(lunar.year+6)%10]) \(branches[(lunar.year+8)%12]))"
    }
}
