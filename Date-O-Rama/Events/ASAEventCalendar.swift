//
//  ASAEventCalendar.swift
//  Date-O-Rama
//
//  Created by אהרן שלמה אדלמן on 2020-05-26.
//  Copyright © 2020 Adelsoft. All rights reserved.
//

import Foundation
import SwiftUI
import CoreLocation
import SwiftAA
import Contacts

struct ASAMatchResult {
    let matches:  Bool
    let startDate:  Date?
    let endDate:  Date?
    let cycle: Int?
    let dayInCycle: Int?
} // struct ASAMatchResult

// MARK: -

class ASAEventCalendar {
    let fileName:  String
    let eventsFile:  ASAEventsFile?
    let error:  Error?
    var otherCalendars:  Dictionary<ASACalendarCode, ASACalendar> = [:]
    
    init(fileName:  String) {
        self.fileName = fileName
        (self.eventsFile, self.error) = ASAEventsFile.builtIn(fileName: fileName)
        
        if eventsFile != nil {
            if eventsFile!.otherCalendarCodes != nil {
                for calendarCode in eventsFile!.otherCalendarCodes! {
                    otherCalendars[calendarCode] = ASACalendarFactory.calendar(code: calendarCode)
                } // for calendarCode in eventsFile!.otherCalendarCodes!
            }
        }
    } // init(fileName:  String)
    
    func events(startDate: Date, endDate: Date, locationData:  ASALocation, eventCalendarName: String, calendarTitle:  String, regionCode:  String?, requestedLocaleIdentifier:  String, calendar:  ASACalendar, clock: ASAClock) -> (dateEvents: Array<ASAEvent>, timeEvents: Array<ASAEvent>) {
        //        debugPrint(#file, #function, startDate, endDate, location, timeZone)
        
        if self.eventsFile == nil {
            // Something went wrong
            return ([], [])
        }
        
        let timeZone: TimeZone = locationData.timeZone
        var now = startDate.addingTimeInterval(endDate.timeIntervalSince(startDate) / 2.0)
        var startOfDay = startDate
        var startOfNextDay = calendar.startOfNextDay(date: startDate, locationData: locationData)
        var dateEvents:  Array<ASAEvent> = []
        var timeEvents:  Array<ASAEvent> = []
        repeat {
            let (tempDateEvents, tempTimeEvents) = self.events(date: now.noon(timeZone: timeZone), locationData: locationData, eventCalendarName: eventCalendarName, calendarTitle: calendarTitle, calendar: calendar, otherCalendars: otherCalendars, regionCode: regionCode, requestedLocaleIdentifier: requestedLocaleIdentifier, startOfDay: startOfDay, startOfNextDay: startOfNextDay, clock: clock)
            for event in tempDateEvents {
                if event.relevant(startDate:  startDate, endDate:  endDate) && !dateEvents.containsDuplicate(of: event) {
                    dateEvents.append(event)
                }
            } // for event in tempDateEvents
            for event in tempTimeEvents {
                if event.relevant(startDate:  startDate, endDate:  endDate) && !timeEvents.containsDuplicate(of: event) {
                    timeEvents.append(event)
                }
            } // for event in tempTimeEvents
            startOfDay = startOfNextDay
            startOfNextDay = calendar.startOfNextDay(date: now, locationData: locationData)
            
            now = startOfDay.addingTimeInterval(startOfNextDay.timeIntervalSince(startOfDay) / 2.0)
            
        } while startOfDay < endDate
        
        return (dateEvents, timeEvents)
    } // func eventDetails(startDate: Date, endDate: Date, locationData:  ASALocation, eventCalendarName: String) -> Array<ASAEvent>
    
    var color:  SwiftUI.Color {
        return self.eventsFile!.calendarColor
    } // var color
    
    func title(localeIdentifier:  String) -> String {
        return self.eventsFile!.title(localeIdentifier: localeIdentifier)
    }
    
    /// Fills in nil fields in one date specification with information from another.
    /// - Parameters:
    ///   - dateSpecification: The date specification which may need information filled in
    ///   - date: The corresponding date.
    ///   - calendar: The relevant calendar object
    ///   - templateDateComponents: The “donor” date description
    /// - Returns: The date description with nil fields filled in
    func tweak(dateSpecification:  ASADateSpecification, date:  Date, calendar:  ASACalendar, templateDateComponents:  ASADateComponents) -> ASADateSpecification {
        var tweakedDateSpecification = dateSpecification
        
        if tweakedDateSpecification.era == nil && templateDateComponents.era != nil {
            tweakedDateSpecification.era = templateDateComponents.era!
        }
        if tweakedDateSpecification.year == nil && templateDateComponents.year != nil {
            tweakedDateSpecification.year = templateDateComponents.year!
        }
        if tweakedDateSpecification.month == nil && templateDateComponents.month != nil {
            tweakedDateSpecification.month = templateDateComponents.month!
        }
        if tweakedDateSpecification.day == nil && templateDateComponents.day != nil {
            tweakedDateSpecification.day = templateDateComponents.day!
        }
        
        if tweakedDateSpecification.day! < 0 {
            let tweakedDate = calendar.date(dateComponents: ASADateComponents(calendar: calendar, locationData: templateDateComponents.locationData, era: tweakedDateSpecification.era, year: tweakedDateSpecification.year, yearForWeekOfYear: nil, quarter: nil, month: tweakedDateSpecification.month, isLeapMonth: nil, weekOfMonth: nil, weekOfYear: nil, weekday: nil, weekdayOrdinal: nil, day: 1, hour: nil, minute: nil, second: nil, nanosecond: nil))
            if tweakedDate != nil {
                let numberOfDaysInMonth = calendar.daysInMonth(for: tweakedDate!, locationData: templateDateComponents.locationData)!
                tweakedDateSpecification.day = tweakedDateSpecification.day! + (numberOfDaysInMonth + 1)
                
                //            debugPrint(#file, #function, "📆 Date:", date, "🔴 Original date specification:", dateSpecification, "🟢 Tweaked date specification:", tweakedDateSpecification, "🗓 Calendar:", calendar, "Template date components:", templateDateComponents)
            }
        }
        return tweakedDateSpecification
    } // func tweak(dateSpecification:  ASADateSpecification, date:  Date, calendar:  ASACalendar) -> ASADateSpecification
    
    fileprivate let MATCH_FAILURE = ASAMatchResult(matches: false, startDate: nil, endDate: nil, cycle: nil, dayInCycle: nil)
    
    func matchTimeChange(timeZone: TimeZone, startOfDay:  Date, startOfNextDay:  Date) -> ASAMatchResult {
        let oneSecondBeforeStartOfDay = startOfDay.addingTimeInterval(-1.0)
        let nextDaylightSavingTimeTransition = timeZone.nextDaylightSavingTimeTransition(after: oneSecondBeforeStartOfDay)
        if nextDaylightSavingTimeTransition != nil {
            let nextTransition: Date = nextDaylightSavingTimeTransition!
            if startOfDay <= nextTransition && nextTransition < startOfNextDay {
                return ASAMatchResult(matches: true, startDate: nextTransition, endDate: nextTransition, cycle: nil, dayInCycle: nil)
            }
        }
        
        return MATCH_FAILURE
    } // func matchTimeChange(timeZone: TimeZone, startOfDay:  Date, startOfNextDay:  Date) -> ASAMatchResult
    
    func matchMoonPhase(startOfDay: Date, startOfNextDay: Date, dateSpecification: ASADateSpecification, components: ASADateComponents) -> ASAMatchResult {
        assert(dateSpecification.miscellaneous.isMoonPhase)
        let phaseType = dateSpecification.miscellaneous!
        
        if phaseType == .firstFullMoon || phaseType == .secondFullMoon {
            // First or second full Moon in month
            let matchesDayNumber = matchNumberedMoonPhaseNumbering(startDateSpecification: dateSpecification, components: components, startOfDay: startOfDay, startOfNextDay: startOfNextDay)
            if !matchesDayNumber.matches {
                return MATCH_FAILURE
            }
        }
        
        let phase = phaseType.swiftAAMoonPhase
        
        let now = JulianDay(startOfDay)
        let luna = Moon(julianDay: now, highPrecision: true)
        
        let julianDayOfNextPhase: JulianDay = luna.time(of: phase, forward: true, mean: false)
        let nextPhase = julianDayOfNextPhase.date
        if nextPhase < startOfNextDay {
            return ASAMatchResult(matches: true, startDate: nextPhase, endDate: nextPhase, cycle: nil, dayInCycle: nil)
        }
        
        return MATCH_FAILURE
    } // func matchMoonPhase(startOfDay: Date, startOfNextDay: Date, dateSpecification: ASADateSpecification, components: ASADateComponents) -> ASAMatchResult

    func matchMoonPhaseRecurrence(dateSpecification:  ASADateSpecification, components: ASADateComponents, startOfDay: Date, startOfNextDay: Date) -> ASAMatchResult {
        assert(dateSpecification.miscellaneous.isMoonPhase)
        let phaseType = dateSpecification.miscellaneous!
        guard let month = dateSpecification.month else { return MATCH_FAILURE }
        guard let day = dateSpecification.day else { return MATCH_FAILURE }
        guard let recurrence = dateSpecification.recurrence else { return MATCH_FAILURE }

        let phase = phaseType.swiftAAMoonPhase
        let calendar = components.calendar
        let startingDateComponents = ASADateComponents(calendar: calendar, locationData: components.locationData, era: components.era, year: components.year, month: month, day: day)
        let startingDate = calendar.date(dateComponents: startingDateComponents)
        
        var now = JulianDay(startingDate!)
        for _ in 1...recurrence {
            let luna = Moon(julianDay: now, highPrecision: true)
            
            now = luna.time(of: phase, forward: true, mean: false)
        } // for i
        
        if dateSpecification.offsetDays != nil {
            now = JulianDay(now.value + Double (dateSpecification.offsetDays!))
        }
        
        let nowDate = now.date

        if startOfDay <= nowDate && nowDate < startOfNextDay {
            return ASAMatchResult(matches: true, startDate: startOfDay, endDate: startOfNextDay, cycle: nil, dayInCycle: nil)
        }
        
        
        return MATCH_FAILURE
    } // func matchMoonPhaseRecurrence(dateSpecification:  ASADateSpecification, components: ASADateComponents, startOfDay: Date, startOfNextDay: Date) -> ASAMatchResult
    
    func matchNumberedMoonPhaseNumbering(startDateSpecification:  ASADateSpecification, components: ASADateComponents, startOfDay:  Date, startOfNextDay:  Date) -> ASAMatchResult {
        // Check the month
        guard let componentsMonth = components.month else {
            return MATCH_FAILURE
        }
        guard let startDateSpecificationMonth = startDateSpecification.month else {
            return MATCH_FAILURE
        }
        if componentsMonth != startDateSpecificationMonth {
            return MATCH_FAILURE
        }
        
        // Check which day this falls on
        guard let componentsDay = components.day else {
            return MATCH_FAILURE
        }
        let CUTOFF = ((12.0 * 60.0) + 44.0) * 60.0 + 2.9
        switch startDateSpecification.miscellaneous! {
        case .firstFullMoon:
            if componentsDay < 30 {
                return ASAMatchResult(matches: true, startDate: nil, endDate: nil, cycle: nil, dayInCycle: nil)
            }
            if componentsDay == 30 {
                guard let secondsSinceMidnight: Double = components.secondsSinceStartOfDay else {
                    return MATCH_FAILURE
                }
                if secondsSinceMidnight < CUTOFF {
                    return ASAMatchResult(matches: true, startDate: nil, endDate: nil, cycle: nil, dayInCycle: nil)
                }
            }
            return MATCH_FAILURE
            
        case.secondFullMoon:
            if componentsDay > 30 {
                return ASAMatchResult(matches: true, startDate: nil, endDate: nil, cycle: nil, dayInCycle: nil)
            }
            guard let secondsSinceMidnight: Double = components.secondsSinceStartOfDay else {
                return MATCH_FAILURE
            }
            if secondsSinceMidnight > CUTOFF {
                return ASAMatchResult(matches: true, startDate: nil, endDate: nil, cycle: nil, dayInCycle: nil)
            }
            return MATCH_FAILURE
            
        default:
            // Should not happen
            return MATCH_FAILURE
        } // switch startDateSpecification.MoonPhase
    } // func matchNumberedMoonPhaseNumbering(startDateSpecification:  ASADateSpecification, components: ASADateComponents, startOfDay:  Date, startOfNextDay:  Date) -> ASAMatchResult
    
    func possibleDateEquinoxOrSolstice(for type: ASAMiscellaneous, now: JulianDay) -> Date? {
        let terra = Earth(julianDay: now, highPrecision: true)
        var possibleDate: Date
        
        switch type {
        case .MarchEquinox:
            let MarchEquinox = terra.equinox(of: .northwardSpring)
            possibleDate = MarchEquinox.date
            
        case .JuneSolstice:
            let JuneSolstice = terra.solstice(of: .northernSummer)
            possibleDate = JuneSolstice.date
            
        case .SeptemberEquinox:
            let SeptemberEquinox = terra.equinox(of: .southwardSpring)
            possibleDate = SeptemberEquinox.date
            
        case .DecemberSolstice:
            let DecemberSolstice = terra.solstice(of: .southernSummer)
            possibleDate = DecemberSolstice.date
            
        default:
            return nil
        } // switch type
        
        return possibleDate
    } // func possibleDateEquinoxOrSolstice(for type: ASAEquinoxOrSolsticeType, now: JulianDay) -> Date?
    
    func matchEquinoxOrSolstice(type: ASAMiscellaneous, startOfDay:  Date, startOfNextDay:  Date, offsetDays: Int) -> ASAMatchResult {
        
        let initialDate = JulianDay(startOfDay)
        guard let dateThisYear = possibleDateEquinoxOrSolstice(for: type, now: initialDate) else {
            return MATCH_FAILURE
        }
        
        let offset = Double(offsetDays) * Date.SECONDS_PER_DAY
        
        let dateThisYearPlusOffset = dateThisYear.addingTimeInterval(offset)
        
        if startOfDay <= dateThisYearPlusOffset && dateThisYearPlusOffset < startOfNextDay {
            return ASAMatchResult(matches: true, startDate: dateThisYearPlusOffset, endDate: dateThisYearPlusOffset, cycle: nil, dayInCycle: nil)
        }
        
        let NUMBER_OF_DAYS_PER_YEAR = 365.2425
        
        if dateThisYearPlusOffset < startOfDay {
            guard let dateLastYear = possibleDateEquinoxOrSolstice(for: type, now: JulianDay(initialDate.value - NUMBER_OF_DAYS_PER_YEAR)) else {
                return MATCH_FAILURE
            }
            let dateLastYearPlusOffset = dateLastYear.addingTimeInterval(offset)
            
            if startOfDay <= dateLastYearPlusOffset && dateLastYearPlusOffset < startOfNextDay {
                return ASAMatchResult(matches: true, startDate: dateLastYearPlusOffset, endDate: dateLastYearPlusOffset, cycle: nil, dayInCycle: nil)
            }
        } else if dateThisYearPlusOffset > startOfNextDay {
            guard let dateNextYear = possibleDateEquinoxOrSolstice(for: type, now: JulianDay(initialDate.value + NUMBER_OF_DAYS_PER_YEAR)) else {
                return MATCH_FAILURE
            }
            let dateNextYearPlusOffset = dateNextYear.addingTimeInterval(offset)
            if startOfDay <= dateNextYearPlusOffset && dateNextYearPlusOffset < startOfNextDay {
                return ASAMatchResult(matches: true, startDate: dateNextYearPlusOffset, endDate: dateNextYearPlusOffset, cycle: nil, dayInCycle: nil)
            }
        }
        
        return MATCH_FAILURE
    } // func matchEquinoxOrSolstice(type: ASAEquinoxOrSolsticeType, startOfDay:  Date, startOfNextDay:  Date) -> ASAMatchResult
    
    func possibleDateForRiseOrSet(for type: ASAPointEventType, now: JulianDay, body: String?, location: ASALocation?) -> Date? {
        switch type {
        case .rise, .set:
            guard let body = body else {
                return nil
            }
            guard let celestialBody = body.celestialBody(julianDay: now) else {
                return nil
            }
            let riseSetTimes = celestialBody.riseTransitSetTimes(for: GeographicCoordinates(location!.location))
            switch type {
            case .rise:
                return riseSetTimes.riseTime?.date
                
            case .set:
                return riseSetTimes.setTime?.date
                
            default:
                return nil
            }
            
        default:
            return nil
        } // switch type
    } // func possibleDateForRiseOrSet(for type: ASAPointEventType, now: JulianDay, body: String?, location: ASALocation?) -> Date?
    
    func matchRiseOrSet(type: ASAPointEventType, startOfDay:  Date, startOfNextDay:  Date, body: String, locationData: ASALocation) -> ASAMatchResult {
        let initialDate: JulianDay = JulianDay(startOfDay.addingTimeInterval(startOfNextDay.timeIntervalSince(startOfDay) / 2.0).noon(timeZone: locationData.timeZone))
        let dateToday = possibleDateForRiseOrSet(for: type, now: initialDate, body: body, location: locationData)
        
        if dateToday != nil {
            if startOfDay <= dateToday! && dateToday! < startOfNextDay {
                return ASAMatchResult(matches: true, startDate: dateToday!, endDate: dateToday!, cycle: nil, dayInCycle: nil)
            }
        }
        
        if dateToday ?? Date.distantPast < startOfDay{
            guard let dateTomorrow = possibleDateForRiseOrSet(for: type, now: initialDate + 1, body: body, location: locationData) else {
                return MATCH_FAILURE
            }
            if startOfDay <= dateTomorrow && dateTomorrow < startOfNextDay {
                return ASAMatchResult(matches: true, startDate: dateTomorrow, endDate: dateTomorrow, cycle: nil, dayInCycle: nil)
            }
        } else if dateToday ?? Date.distantFuture >= startOfNextDay {
            guard let dateYesterday = possibleDateForRiseOrSet(for: type, now: initialDate - 1, body: body, location: locationData) else {
                return MATCH_FAILURE
            }
            if startOfDay <= dateYesterday && dateYesterday < startOfNextDay {
                return ASAMatchResult(matches: true, startDate: dateYesterday, endDate: dateYesterday, cycle: nil, dayInCycle: nil)
            }
        }
        
        return MATCH_FAILURE
    } // func matchRiseOrSet(type: ASAPointEventType, startOfDay:  Date, startOfNextDay:  Date, body: String, locationData: ASALocation) -> ASAMatchResult
    
    func possibleDateForTwilight(now: JulianDay, degreesAboveHorizon: Double, rising: Bool, offset: TimeInterval, location: ASALocation) -> Date? {
        let terra = Earth(julianDay: now, highPrecision: true)
        let coordinates = GeographicCoordinates(location.location)
        
        let twilightTimes = terra.twilights(forSunAltitude: Degree(degreesAboveHorizon), coordinates: coordinates)
        switch rising {
        case true:
            guard let riseTime = twilightTimes.riseTime else {
                return nil
            }
            return riseTime.date + offset
            
        case false:
            guard let setTime = twilightTimes.setTime else {
                return nil
            }
            return setTime.date + offset
        } // switch rising
    } // func possibleDateForTwilight(now: JulianDay, degreesAboveHorizon: Double, rising: Bool, offset: TimeInterval, location: ASALocation) -> Date?
    
    func matchTwilight(startOfDay:  Date, startOfNextDay:  Date, degreesBelowHorizon: Double, rising: Bool, offset: TimeInterval, locationData: ASALocation) -> ASAMatchResult {
        let initialDate: JulianDay = JulianDay(startOfDay.addingTimeInterval(startOfNextDay.timeIntervalSince(startOfDay) / 2.0).noon(timeZone: locationData.timeZone))
        let degreesAboveHorizon = -degreesBelowHorizon
        let dateToday = possibleDateForTwilight(now: initialDate, degreesAboveHorizon: degreesAboveHorizon, rising: rising, offset: offset, location: locationData)
        
        if dateToday != nil {
            if startOfDay <= dateToday! && dateToday! < startOfNextDay {
                return ASAMatchResult(matches: true, startDate: dateToday!, endDate: dateToday!, cycle: nil, dayInCycle: nil)
            }
        }
        
        if dateToday ?? Date.distantPast < startOfDay{
            guard let dateTomorrow = possibleDateForTwilight(now: initialDate + 1, degreesAboveHorizon: degreesAboveHorizon, rising: rising, offset: offset, location: locationData) else {
                return MATCH_FAILURE
            }
            if startOfDay <= dateTomorrow && dateTomorrow < startOfNextDay {
                return ASAMatchResult(matches: true, startDate: dateTomorrow, endDate: dateTomorrow, cycle: nil, dayInCycle: nil)
            }
        } else if dateToday ?? Date.distantFuture >= startOfNextDay {
            guard let dateYesterday = possibleDateForTwilight(now: initialDate - 1, degreesAboveHorizon: degreesAboveHorizon, rising: rising, offset: offset, location: locationData) else {
                return MATCH_FAILURE
            }
            if startOfDay <= dateYesterday && dateYesterday < startOfNextDay {
                return ASAMatchResult(matches: true, startDate: dateYesterday, endDate: dateYesterday, cycle: nil, dayInCycle: nil)
            }
        }
        
        return MATCH_FAILURE
    } // func matchTwilight(startOfDay:  Date, startOfNextDay:  Date, degreesBelowHorizon: Double, rising: Bool, offset: TimeInterval, locationData: ASALocation) -> ASAMatchResult
    
    fileprivate func matchOneYear(date: Date, calendar: ASACalendar, locationData: ASALocation, tweakedStartDateSpecification: ASADateSpecification, components: ASADateComponents, type: ASAEventSpecificationType) -> ASAMatchResult {
        let matches = self.matchOneYear(date: date, calendar: calendar, locationData: locationData, dateSpecification: tweakedStartDateSpecification, components: components)
        if matches {
            let startDate = tweakedStartDateSpecification.date(dateComponents: components, calendar: calendar, isEndDate: false, baseDate: date, type: type)
            let endDate = tweakedStartDateSpecification.date(dateComponents: components, calendar: calendar, isEndDate: true, baseDate: date, type: type)
            return ASAMatchResult(matches: true, startDate: startDate, endDate: endDate, cycle: nil, dayInCycle: nil)
        } else {
            return MATCH_FAILURE
        }
    } // func matchOneYear(date: Date, calendar: ASACalendar, locationData: ASALocation, tweakedStartDateSpecification: ASADateSpecification, components: ASADateComponents) -> ASAMatchResult
    
    fileprivate func matchMultiYear(endDateSpecification: ASADateSpecification?, components: ASADateComponents, startDateSpecification: ASADateSpecification, calendar: ASACalendar, date: Date, type: ASAEventSpecificationType) -> ASAMatchResult {
        assert(endDateSpecification != nil)
        
        let dateEY: Array<Int?>      = components.EY
        let startDateEY: Array<Int?> = startDateSpecification.EY
        let endDateEY: Array<Int?>   = endDateSpecification!.EY
        let within: Bool = dateEY.isWithin(start: startDateEY,end: endDateEY)
        
        if !within {
            return MATCH_FAILURE
        }
        
        let (filledInStartDateEY, filledInEndDateEY) = dateEY.fillInFor(start: startDateEY,end: endDateEY)
        
        let tweakedStartDateSpecification = startDateSpecification.fillIn(EY: filledInStartDateEY)
        
        let tweakedEndDateSpecification = endDateSpecification!.fillIn(EY: filledInEndDateEY)
        
        let startDate = tweakedStartDateSpecification.date(dateComponents: components, calendar: calendar, isEndDate: false, baseDate: date, type: type)
        let endDate = tweakedEndDateSpecification.date(dateComponents: components, calendar: calendar, isEndDate: true, baseDate: date, type: type)
        return ASAMatchResult(matches: true, startDate: startDate, endDate: endDate, cycle: nil, dayInCycle: nil)
    } // func matchMultiYear(endDateSpecification: ASADateSpecification?, components: ASADateComponents, startDateSpecification: ASADateSpecification, calendar: ASACalendar, date: Date) -> ASAMatchResult
    
    fileprivate func matchOneWeek(date: Date, calendar: ASACalendar, locationData: ASALocation, tweakedStartDateSpecification: ASADateSpecification, components: ASADateComponents, type: ASAEventSpecificationType) -> ASAMatchResult {
        let matchesOneMonth = self.matchOneMonth(date: date, calendar: calendar, locationData: locationData, dateSpecification: tweakedStartDateSpecification, components: components)
        if !matchesOneMonth {
            return MATCH_FAILURE
        }
        
        if calendar is ASACalendarWithWeeks {
            let day = components.day!
            let daysPerWeek = (calendar as! any ASACalendarWithWeeks as ASACalendarWithWeeks).daysPerWeek
            let daysInMonth = calendar.daysInMonth(for: date, locationData: components.locationData) ?? 1

            let span = daysOf(fullWeek: tweakedStartDateSpecification.fullWeek!, day: day, weekday: components.weekday!, daysPerWeek: daysPerWeek, monthLength: daysInMonth, firstDayOfWeek: (tweakedStartDateSpecification.firstDayOfWeek ?? ASADateSpecification.defaultFirstDayOfWeek).rawValue)
            guard let (startDay, endDay) = span else { return MATCH_FAILURE }
            if startDay <= day && day <= endDay {
                // Matches
                var weekStartSpecification = tweakedStartDateSpecification
                weekStartSpecification.day = startDay
                var weekEndSpecification = tweakedStartDateSpecification
                weekEndSpecification.day = endDay
                
                let startDate = weekStartSpecification.date(dateComponents: components, calendar: calendar, isEndDate: false, baseDate: date, type: type)
                let endDate = weekEndSpecification.date(dateComponents: components, calendar: calendar, isEndDate: true, baseDate: date, type: type)
                return ASAMatchResult(matches: true, startDate: startDate, endDate: endDate, cycle: nil, dayInCycle: nil)
            }
        }

        return MATCH_FAILURE
    } // fileprivate func matchOneWeek(date: Date, calendar: ASACalendar, locationData: ASALocation, tweakedStartDateSpecification: ASADateSpecification, components: ASADateComponents, type: ASAEventSpecificationType) -> ASAMatchResult
    
    fileprivate func matchOneMonth(date: Date, calendar: ASACalendar, locationData: ASALocation, tweakedStartDateSpecification: ASADateSpecification, components: ASADateComponents, type: ASAEventSpecificationType) -> ASAMatchResult {
        let matches = self.matchOneMonth(date: date, calendar: calendar, locationData: locationData, dateSpecification: tweakedStartDateSpecification, components: components)
        if matches {
            let startDate = tweakedStartDateSpecification.date(dateComponents: components, calendar: calendar, isEndDate: false, baseDate: date, type: type)
            let endDate = tweakedStartDateSpecification.date(dateComponents: components, calendar: calendar, isEndDate: true, baseDate: date, type: type)
            return ASAMatchResult(matches: true, startDate: startDate, endDate: endDate, cycle: nil, dayInCycle: nil)
        } else {
            return MATCH_FAILURE
        }
    } // func matchOneMonth(date: Date, calendar: ASACalendar, locationData: ASALocation, tweakedStartDateSpecification: ASADateSpecification, components: ASADateComponents) -> ASAMatchResult
    
    fileprivate func matchMultiMonth(startDateSpecification: ASADateSpecification, endDateSpecification: ASADateSpecification, date: Date, calendar: ASACalendar, locationData: ASALocation, components: ASADateComponents, type: ASAEventSpecificationType) -> ASAMatchResult {
        if !matchOneYear(date: date, calendar: calendar, locationData: locationData, dateSpecification: startDateSpecification, components: components) {
            return MATCH_FAILURE
        }
        
        let dateEYM: Array<Int?>      = components.EYM
        let startDateEYM: Array<Int?> = startDateSpecification.EYM
        let endDateEYM: Array<Int?>   = endDateSpecification.EYM
        let within: Bool = dateEYM.isWithin(start: startDateEYM,end: endDateEYM)
        
        if !within {
            return MATCH_FAILURE
        }
        
        let (filledInStartDateEYM, filledInEndDateEYM) = dateEYM.fillInFor(start: startDateEYM,end: endDateEYM)
        
        let tweakedStartDateSpecification = startDateSpecification.fillIn(EYM: filledInStartDateEYM)
        
        let tweakedEndDateSpecification = endDateSpecification.fillIn(EYM: filledInEndDateEYM)
        
        let startDate = tweakedStartDateSpecification.date(dateComponents: components, calendar: calendar, isEndDate: false, baseDate: date, type: type)
        let endDate = tweakedEndDateSpecification.date(dateComponents: components, calendar: calendar, isEndDate: true, baseDate: date, type: type)
        return ASAMatchResult(matches: true, startDate: startDate, endDate: endDate, cycle: nil, dayInCycle: nil)
    } // func matchMultiMonth(startDateSpecification: ASADateSpecification, endDateSpecification: ASADateSpecification, date: Date, calendar: ASACalendar, locationData: ASALocation, components: ASADateComponents) -> ASAMatchResult
    
    func matchEasterEvent(date: Date, calendar: ASACalendar, startDateSpecification: ASADateSpecification, components: ASADateComponents, startOfDay: Date, startOfNextDay: Date, dateMJD: Int) -> ASAMatchResult {
        if !(calendar is ASACalendarWithEaster) {
            return MATCH_FAILURE
        }
        
        guard let componentsEra = components.era else {
            return MATCH_FAILURE
        }
        
        guard let componentsYear = components.year else {
                return MATCH_FAILURE
            }
            
        let easterStuff = (calendar as! ASACalendarWithEaster).calculateEaster(era: componentsEra, year: componentsYear)
        if easterStuff == nil {
            return MATCH_FAILURE
        }
        let (easterMonth, easterDay) = (easterStuff!.0, easterStuff!.1)
        
        guard let componentsMonth = components.month else {
            return MATCH_FAILURE
        }
        guard let componentsDay = components.day else {
            return MATCH_FAILURE
        }
        
        let offsetDays = startDateSpecification.offsetDays ?? 0
        if offsetDays == 0 {
            if componentsMonth == easterMonth && componentsDay == easterDay {
                return ASAMatchResult(matches: true, startDate: startOfDay, endDate: startOfNextDay, cycle: nil, dayInCycle: nil)
            } else {
                return MATCH_FAILURE
            }
        }
        
        // Nonzero offset from Easter events
        let locationData = components.locationData
        let timeZone: TimeZone = locationData.timeZone
        
        let easterDateComponents = ASADateComponents(calendar: calendar, locationData: locationData, era: components.era, year: components.year, yearForWeekOfYear: nil, quarter: nil, month: easterMonth, isLeapMonth: nil, weekOfMonth: nil, weekOfYear: nil, weekday: nil, weekdayOrdinal: nil, day: easterDay)
        let easterDate = easterDateComponents.date
        let easterMJD = easterDate!.localModifiedJulianDay(timeZone: timeZone)
        let easterEventMJD = easterMJD + offsetDays
        
        if dateMJD == easterEventMJD {
            return ASAMatchResult(matches: true, startDate: startOfDay, endDate: startOfNextDay, cycle: nil, dayInCycle: nil)
        } else {
            return MATCH_FAILURE
        }
    } // func matchEasterEvent(date: Date, calendar: ASACalendar, startDateSpecification: ASADateSpecification, components: ASADateComponents, startOfDay: Date, startOfNextDay: Date, dateMJD: Int) -> ASAMatchResult
    
    fileprivate func matchIslamicPrayerTime(tweakedStartDateSpecification: ASADateSpecification, date: Date, locationData: ASALocation) -> ASAMatchResult {
        var event: ASAIslamicPrayerTimeEvent
        switch tweakedStartDateSpecification.pointEventType {
        case .fajrMWL, .fajrISNA, .fajrEgypt, .fajrJafari, .fajrMakkah, .fajrTehran, .fajrKarachi, .fajrMWLMidnight, .fajrISNAMidnight, .fajrEgyptMidnight, .fajrJafariMidnight, .fajrMakkahMidnight, .fajrTehranMidnight, .fajrKarachiMidnight, .fajrMWLOneSeventh, .fajrISNAOneSeventh, .fajrEgyptOneSeventh, .fajrJafariOneSeventh, .fajrMakkahOneSeventh, .fajrTehranOneSeventh, .fajrKarachiOneSeventh, .fajrMWLAngleBased, .fajrISNAAngleBased, .fajrEgyptAngleBased, .fajrJafariAngleBased, .fajrMakkahAngleBased, .fajrTehranAngleBased, .fajrKarachiAngleBased:
            event = .fajr
            
        case .dhuhrMWL, .dhuhrISNA, .dhuhrEgypt, .dhuhrJafari, .dhuhrMakkah, .dhuhrTehran, .dhuhrKarachi, .dhuhrMWLMidnight, .dhuhrISNAMidnight, .dhuhrEgyptMidnight, .dhuhrJafariMidnight, .dhuhrMakkahMidnight, .dhuhrTehranMidnight, .dhuhrKarachiMidnight, .dhuhrMWLOneSeventh, .dhuhrISNAOneSeventh, .dhuhrEgyptOneSeventh, .dhuhrJafariOneSeventh, .dhuhrMakkahOneSeventh, .dhuhrTehranOneSeventh, .dhuhrKarachiOneSeventh, .dhuhrMWLAngleBased, .dhuhrISNAAngleBased, .dhuhrEgyptAngleBased, .dhuhrJafariAngleBased, .dhuhrMakkahAngleBased, .dhuhrTehranAngleBased, .dhuhrKarachiAngleBased:
            event = .dhuhr
            
        case .asrHanafiMWL, .asrShafiiMWL, .asrHanafiISNA, .asrShafiiISNA, .asrHanafiEgypt, .asrShafiiEgypt, .asrHanafiJafari, .asrHanafiMakkah, .asrHanafiTehran, .asrShafiiJafari, .asrShafiiMakkah, .asrShafiiTehran, .asrHanafiKarachi, .asrShafiiKarachi, .asrHanafiMWLMidnight, .asrShafiiMWLMidnight, .asrHanafiISNAMidnight, .asrShafiiISNAMidnight, .asrHanafiEgyptMidnight, .asrShafiiEgyptMidnight, .asrHanafiJafariMidnight, .asrHanafiMakkahMidnight, .asrHanafiTehranMidnight, .asrShafiiJafariMidnight, .asrShafiiMakkahMidnight, .asrShafiiTehranMidnight, .asrHanafiKarachiMidnight, .asrShafiiKarachiMidnight, .asrHanafiMWLOneSeventh, .asrShafiiMWLOneSeventh, .asrHanafiISNAOneSeventh, .asrShafiiISNAOneSeventh, .asrHanafiEgyptOneSeventh, .asrShafiiEgyptOneSeventh, .asrHanafiJafariOneSeventh, .asrHanafiMakkahOneSeventh, .asrHanafiTehranOneSeventh, .asrShafiiJafariOneSeventh, .asrShafiiMakkahOneSeventh, .asrShafiiTehranOneSeventh, .asrHanafiKarachiOneSeventh, .asrShafiiKarachiOneSeventh, .asrHanafiMWLAngleBased, .asrShafiiMWLAngleBased, .asrHanafiISNAAngleBased, .asrShafiiISNAAngleBased, .asrHanafiEgyptAngleBased, .asrShafiiEgyptAngleBased, .asrHanafiJafariAngleBased, .asrHanafiMakkahAngleBased, .asrHanafiTehranAngleBased, .asrShafiiJafariAngleBased, .asrShafiiMakkahAngleBased, .asrShafiiTehranAngleBased, .asrHanafiKarachiAngleBased, .asrShafiiKarachiAngleBased:
            event = .asr
            
        case .maghribMWL, .maghribISNA, .maghribEgypt, .maghribJafari, .maghribMakkah, .maghribTehran, .maghribKarachi, .maghribMWLMidnight, .maghribISNAMidnight, .maghribEgyptMidnight, .maghribJafariMidnight, .maghribMakkahMidnight, .maghribTehranMidnight, .maghribKarachiMidnight, .maghribMWLOneSeventh, .maghribISNAOneSeventh, .maghribEgyptOneSeventh, .maghribJafariOneSeventh, .maghribMakkahOneSeventh, .maghribTehranOneSeventh, .maghribKarachiOneSeventh, .maghribMWLAngleBased, .maghribISNAAngleBased, .maghribEgyptAngleBased, .maghribJafariAngleBased, .maghribMakkahAngleBased, .maghribTehranAngleBased, .maghribKarachiAngleBased:
            event = .maghrib
            
        case .ishaMWL, .ishaISNA, .ishaEgypt, .ishaJafari, .ishaMakkah, .ishaTehran, .ishaKarachi, .ishaMWLMidnight, .ishaISNAMidnight, .ishaEgyptMidnight, .ishaJafariMidnight, .ishaMakkahMidnight, .ishaTehranMidnight, .ishaKarachiMidnight, .ishaMWLOneSeventh, .ishaISNAOneSeventh, .ishaEgyptOneSeventh, .ishaJafariOneSeventh, .ishaMakkahOneSeventh, .ishaTehranOneSeventh, .ishaKarachiOneSeventh, .ishaMWLAngleBased, .ishaISNAAngleBased, .ishaEgyptAngleBased, .ishaJafariAngleBased, .ishaMakkahAngleBased, .ishaTehranAngleBased, .ishaKarachiAngleBased:
            event = .isha
            
        default:
            return MATCH_FAILURE
        } // switch tweakedStartDateSpecification.pointEventType
        
        let latitude: CLLocationDegrees = locationData.location.coordinate.latitude
        let longitude: CLLocationDegrees = locationData.location.coordinate.longitude
        let calcMethod: ASACalculationMethod = {
            switch tweakedStartDateSpecification.pointEventType {
            case .generic, .twilightRising, .twilightSetting, .solarTimeSunriseSunset, .solarTimeDawn72MinutesDusk72Minutes, .rise, .set, .none:
                fatalError()
            case .fajrJafari, .dhuhrJafari, .asrShafiiJafari, .asrHanafiJafari, .maghribJafari, .ishaJafari, .fajrJafariMidnight, .dhuhrJafariMidnight, .asrShafiiJafariMidnight, .asrHanafiJafariMidnight, .maghribJafariMidnight, .ishaJafariMidnight, .fajrJafariOneSeventh, .dhuhrJafariOneSeventh, .asrShafiiJafariOneSeventh, .asrHanafiJafariOneSeventh, .maghribJafariOneSeventh, .ishaJafariOneSeventh, .fajrJafariAngleBased, .dhuhrJafariAngleBased, .asrShafiiJafariAngleBased, .asrHanafiJafariAngleBased, .maghribJafariAngleBased, .ishaJafariAngleBased:
                return .jafari
            case .fajrKarachi, .dhuhrKarachi, .asrShafiiKarachi, .asrHanafiKarachi, .maghribKarachi, .ishaKarachi, .fajrKarachiMidnight, .dhuhrKarachiMidnight, .asrShafiiKarachiMidnight, .asrHanafiKarachiMidnight, .maghribKarachiMidnight, .ishaKarachiMidnight, .fajrKarachiOneSeventh, .dhuhrKarachiOneSeventh, .asrShafiiKarachiOneSeventh, .asrHanafiKarachiOneSeventh, .maghribKarachiOneSeventh, .ishaKarachiOneSeventh, .fajrKarachiAngleBased, .dhuhrKarachiAngleBased, .asrShafiiKarachiAngleBased, .asrHanafiKarachiAngleBased, .maghribKarachiAngleBased, .ishaKarachiAngleBased:
                return .karachi
            case .fajrISNA, .dhuhrISNA, .asrShafiiISNA, .asrHanafiISNA, .maghribISNA, .ishaISNA, .fajrISNAMidnight, .dhuhrISNAMidnight, .asrShafiiISNAMidnight, .asrHanafiISNAMidnight, .maghribISNAMidnight, .ishaISNAMidnight, .fajrISNAOneSeventh, .dhuhrISNAOneSeventh, .asrShafiiISNAOneSeventh, .asrHanafiISNAOneSeventh, .maghribISNAOneSeventh, .ishaISNAOneSeventh, .fajrISNAAngleBased, .dhuhrISNAAngleBased, .asrShafiiISNAAngleBased, .asrHanafiISNAAngleBased, .maghribISNAAngleBased, .ishaISNAAngleBased:
                return .isna
            case .fajrMWL, .dhuhrMWL, .asrShafiiMWL, .asrHanafiMWL, .maghribMWL, .ishaMWL, .fajrMWLMidnight, .dhuhrMWLMidnight, .asrShafiiMWLMidnight, .asrHanafiMWLMidnight, .maghribMWLMidnight, .ishaMWLMidnight, .fajrMWLOneSeventh, .dhuhrMWLOneSeventh, .asrShafiiMWLOneSeventh, .asrHanafiMWLOneSeventh, .maghribMWLOneSeventh, .ishaMWLOneSeventh, .fajrMWLAngleBased, .dhuhrMWLAngleBased, .asrShafiiMWLAngleBased, .asrHanafiMWLAngleBased, .maghribMWLAngleBased, .ishaMWLAngleBased:
                return .mwl
            case .fajrMakkah, .dhuhrMakkah, .asrShafiiMakkah, .asrHanafiMakkah, .maghribMakkah, .ishaMakkah, .fajrMakkahMidnight, .dhuhrMakkahMidnight, .asrShafiiMakkahMidnight, .asrHanafiMakkahMidnight, .maghribMakkahMidnight, .ishaMakkahMidnight, .fajrMakkahOneSeventh, .dhuhrMakkahOneSeventh, .asrShafiiMakkahOneSeventh, .asrHanafiMakkahOneSeventh, .maghribMakkahOneSeventh, .ishaMakkahOneSeventh, .fajrMakkahAngleBased, .dhuhrMakkahAngleBased, .asrShafiiMakkahAngleBased, .asrHanafiMakkahAngleBased, .maghribMakkahAngleBased, .ishaMakkahAngleBased:
                return .makkah
            case .fajrEgypt, .dhuhrEgypt, .asrShafiiEgypt, .asrHanafiEgypt, .maghribEgypt, .ishaEgypt, .fajrEgyptMidnight, .dhuhrEgyptMidnight, .asrShafiiEgyptMidnight, .asrHanafiEgyptMidnight, .maghribEgyptMidnight, .ishaEgyptMidnight, .fajrEgyptOneSeventh, .dhuhrEgyptOneSeventh, .asrShafiiEgyptOneSeventh, .asrHanafiEgyptOneSeventh, .maghribEgyptOneSeventh, .ishaEgyptOneSeventh, .fajrEgyptAngleBased, .dhuhrEgyptAngleBased, .asrShafiiEgyptAngleBased, .asrHanafiEgyptAngleBased, .maghribEgyptAngleBased, .ishaEgyptAngleBased:                return .egypt
            case .fajrTehran, .dhuhrTehran, .asrShafiiTehran, .asrHanafiTehran, .maghribTehran, .ishaTehran, .fajrTehranMidnight, .dhuhrTehranMidnight, .asrShafiiTehranMidnight, .asrHanafiTehranMidnight, .maghribTehranMidnight, .ishaTehranMidnight, .fajrTehranOneSeventh, .dhuhrTehranOneSeventh, .asrShafiiTehranOneSeventh, .asrHanafiTehranOneSeventh, .maghribTehranOneSeventh, .ishaTehranOneSeventh, .fajrTehranAngleBased, .dhuhrTehranAngleBased, .asrShafiiTehranAngleBased, .asrHanafiTehranAngleBased, .maghribTehranAngleBased, .ishaTehranAngleBased:                return .tehran
            }
        }()
        let isAsrHanafi: Bool = {
            switch tweakedStartDateSpecification.pointEventType {
            case .asrHanafiMWL, .asrHanafiISNA, .asrHanafiEgypt, .asrHanafiJafari, .asrHanafiMakkah, .asrHanafiTehran, .asrHanafiKarachi, .asrHanafiMWLMidnight, .asrHanafiISNAMidnight, .asrHanafiEgyptMidnight, .asrHanafiJafariMidnight, .asrHanafiMakkahMidnight, .asrHanafiTehranMidnight, .asrHanafiKarachiMidnight, .asrHanafiMWLOneSeventh, .asrHanafiISNAOneSeventh, .asrHanafiEgyptOneSeventh, .asrHanafiJafariOneSeventh, .asrHanafiMakkahOneSeventh, .asrHanafiTehranOneSeventh, .asrHanafiKarachiOneSeventh, .asrHanafiMWLAngleBased, .asrHanafiISNAAngleBased, .asrHanafiEgyptAngleBased, .asrHanafiJafariAngleBased, .asrHanafiMakkahAngleBased, .asrHanafiTehranAngleBased, .asrHanafiKarachiAngleBased:
                return true
                
            default:
                return false
            }
        }()
        let asrJuristic: ASAJuristicMethodForAsr = isAsrHanafi ? .hanafi : .shafii
        let dhuhrMinutes: Double = tweakedStartDateSpecification.dhuhrMinutes ?? 0.0
        let adjustHighLats: ASAAdjustingMethodForHigherLatitudes = {
            switch tweakedStartDateSpecification.pointEventType ?? .generic {
        case .generic, .twilightRising, .twilightSetting, .solarTimeSunriseSunset, .solarTimeDawn72MinutesDusk72Minutes, .rise, .set:
            fatalError()
        case .fajrMWL, .fajrISNA, .fajrEgypt, .fajrJafari, .fajrMakkah, .fajrTehran, .fajrKarachi, .dhuhrMWL, .dhuhrISNA, .dhuhrEgypt, .dhuhrJafari, .dhuhrMakkah, .dhuhrTehran, .dhuhrKarachi, .asrHanafiMWL, .asrShafiiMWL, .asrHanafiISNA, .asrShafiiISNA, .asrHanafiEgypt, .asrShafiiEgypt, .asrHanafiJafari, .asrHanafiMakkah, .asrHanafiTehran, .asrShafiiJafari, .asrShafiiMakkah, .asrShafiiTehran, .asrHanafiKarachi, .asrShafiiKarachi, .maghribMWL, .maghribISNA, .maghribEgypt, .maghribJafari, .maghribMakkah, .maghribTehran, .maghribKarachi, .ishaMWL, .ishaISNA, .ishaEgypt, .ishaJafari, .ishaMakkah, .ishaTehran, .ishaKarachi:
            return .none
        case .fajrMWLMidnight,  .fajrISNAMidnight,  .fajrEgyptMidnight,  .fajrJafariMidnight,  .fajrMakkahMidnight,  .fajrTehranMidnight,  .fajrKarachiMidnight,  .dhuhrMWLMidnight,  .dhuhrISNAMidnight,  .dhuhrEgyptMidnight,  .dhuhrJafariMidnight,  .dhuhrMakkahMidnight,  .dhuhrTehranMidnight,  .dhuhrKarachiMidnight,  .asrHanafiMWLMidnight,  .asrShafiiMWLMidnight,  .asrHanafiISNAMidnight,  .asrShafiiISNAMidnight,  .asrHanafiEgyptMidnight,  .asrShafiiEgyptMidnight,  .asrHanafiJafariMidnight,  .asrHanafiMakkahMidnight,  .asrHanafiTehranMidnight,  .asrShafiiJafariMidnight,  .asrShafiiMakkahMidnight,  .asrShafiiTehranMidnight,  .asrHanafiKarachiMidnight,  .asrShafiiKarachiMidnight,  .maghribMWLMidnight,  .maghribISNAMidnight,  .maghribEgyptMidnight,  .maghribJafariMidnight,  .maghribMakkahMidnight,  .maghribTehranMidnight,  .maghribKarachiMidnight,  .ishaMWLMidnight,  .ishaISNAMidnight,  .ishaEgyptMidnight,  .ishaJafariMidnight,  .ishaMakkahMidnight,  .ishaTehranMidnight,  .ishaKarachiMidnight:
            return .midnight
        case .fajrMWLOneSeventh,  .fajrISNAOneSeventh,  .fajrEgyptOneSeventh,  .fajrJafariOneSeventh,  .fajrMakkahOneSeventh,  .fajrTehranOneSeventh,  .fajrKarachiOneSeventh,  .dhuhrMWLOneSeventh,  .dhuhrISNAOneSeventh,  .dhuhrEgyptOneSeventh,  .dhuhrJafariOneSeventh,  .dhuhrMakkahOneSeventh,  .dhuhrTehranOneSeventh,  .dhuhrKarachiOneSeventh,  .asrHanafiMWLOneSeventh,  .asrShafiiMWLOneSeventh,  .asrHanafiISNAOneSeventh,  .asrShafiiISNAOneSeventh,  .asrHanafiEgyptOneSeventh,  .asrShafiiEgyptOneSeventh,  .asrHanafiJafariOneSeventh,  .asrHanafiMakkahOneSeventh,  .asrHanafiTehranOneSeventh,  .asrShafiiJafariOneSeventh,  .asrShafiiMakkahOneSeventh,  .asrShafiiTehranOneSeventh,  .asrHanafiKarachiOneSeventh,  .asrShafiiKarachiOneSeventh,  .maghribMWLOneSeventh,  .maghribISNAOneSeventh,  .maghribEgyptOneSeventh,  .maghribJafariOneSeventh,  .maghribMakkahOneSeventh,  .maghribTehranOneSeventh,  .maghribKarachiOneSeventh,  .ishaMWLOneSeventh,  .ishaISNAOneSeventh,  .ishaEgyptOneSeventh,  .ishaJafariOneSeventh,  .ishaMakkahOneSeventh,  .ishaTehranOneSeventh,  .ishaKarachiOneSeventh:
            return .oneSeventh
        case .fajrMWLAngleBased,  .fajrISNAAngleBased,  .fajrEgyptAngleBased,  .fajrJafariAngleBased,  .fajrMakkahAngleBased,  .fajrTehranAngleBased,  .fajrKarachiAngleBased,  .dhuhrMWLAngleBased,  .dhuhrISNAAngleBased,  .dhuhrEgyptAngleBased,  .dhuhrJafariAngleBased,  .dhuhrMakkahAngleBased,  .dhuhrTehranAngleBased,  .dhuhrKarachiAngleBased,  .asrHanafiMWLAngleBased,  .asrShafiiMWLAngleBased,  .asrHanafiISNAAngleBased,  .asrShafiiISNAAngleBased,  .asrHanafiEgyptAngleBased,  .asrShafiiEgyptAngleBased,  .asrHanafiJafariAngleBased,  .asrHanafiMakkahAngleBased,  .asrHanafiTehranAngleBased,  .asrShafiiJafariAngleBased,  .asrShafiiMakkahAngleBased,  .asrShafiiTehranAngleBased,  .asrHanafiKarachiAngleBased,  .asrShafiiKarachiAngleBased,  .maghribMWLAngleBased,  .maghribISNAAngleBased,  .maghribEgyptAngleBased,  .maghribJafariAngleBased,  .maghribMakkahAngleBased,  .maghribTehranAngleBased,  .maghribKarachiAngleBased,  .ishaMWLAngleBased,  .ishaISNAAngleBased,  .ishaEgyptAngleBased,  .ishaJafariAngleBased,  .ishaMakkahAngleBased,  .ishaTehranAngleBased,  .ishaKarachiAngleBased:
            return .angleBased
        }
        }()
        let events = date.prayerTimesSunsetTransition(latitude: latitude, longitude: longitude, calcMethod: calcMethod, asrJuristic: asrJuristic, dhuhrMinutes: dhuhrMinutes, adjustHighLats: adjustHighLats, events: [event])
        let startDate = events![event]
        return ASAMatchResult(matches: true, startDate: startDate, endDate: startDate, cycle: nil, dayInCycle: nil)
    } // func matchIslamicPrayerTime(_ tweakedStartDateSpecification: ASADateSpecification, _ date: Date, _ locationData: ASALocation) -> ASAMatchResult
    
    fileprivate func dayForFullWeek(calendar: any ASACalendar, locationData: ASALocation, dateEYMD: [Int?], descriptionMonth: Int, descriptionWeekDay: Int?, descriptionFullWeek: Int?, components: ASADateComponents, daysPerWeek: Int, descriptionFirstDayOfWeek: Int) -> Int {
        let newComponents = ASADateComponents(calendar: calendar, locationData: locationData, era: dateEYMD[0], year: dateEYMD[1], month: descriptionMonth, day: 1)
        let newDate = newComponents.date
        let numberOfDaysInMonth = calendar.daysInMonth(for: newDate!, locationData: locationData) ?? 1
        let day = dayGiven(weekdayOfFullWeek: descriptionWeekDay ?? 0, fullWeek: descriptionFullWeek!, day: components.day ?? 0, weekday: components.weekday ?? 0, daysPerWeek: daysPerWeek, monthLength: numberOfDaysInMonth, firstDayOfWeek: descriptionFirstDayOfWeek)
        return day
    }
    
    func matchMultiDay(components: ASADateComponents, startDateSpecification: ASADateSpecification, endDateSpecification: ASADateSpecification?) -> (matches: Bool, startDateSpecification: ASADateSpecification?, endDateSpecification: ASADateSpecification?) {
        // TODO:  Could use improvement to support month/day of week/occurrence of weekday events
        
        let calendar = components.calendar
//        let locationData = components.locationData
                
        let NO_MATCH: (matches: Bool, startDateSpecification: ASADateSpecification?, endDateSpecification: ASADateSpecification?) = (false, nil, nil)
        
        // Resolve each Easter-relative boundary independently before applying the
        // ordinary multi-day date-range matching rules.
        var startDateSpecification = startDateSpecification
        var endDateSpecification = endDateSpecification

        func resolvingEasterOffset(in specification: ASADateSpecification?) -> ASADateSpecification? {
            guard var specification,
                  specification.miscellaneous.isEaster else {
                return specification
            }
            guard let easterCalendar = calendar as? ASACalendarWithEaster,
                  let era = components.era,
                  let year = components.year,
                  let (month, day) = easterCalendar.calculateEaster(era: era, year: year) else {
                return nil
            }

            let locationData = components.locationData
            guard let easterDate = ASADateComponents(
                calendar: calendar,
                locationData: locationData,
                era: era,
                year: year,
                month: month,
                day: day
            ).date else {
                return nil
            }

            // Use the same local-day arithmetic as single-day Easter events so offsets
            // remain consistent across daylight-saving transitions.
            let easterMJD = easterDate.localModifiedJulianDay(timeZone: locationData.timeZone)
            let offsetMJD = easterMJD + (specification.offsetDays ?? 0)
            let resolvedDate = Date.date(
                localModifiedJulianDay: offsetMJD,
                timeZone: locationData.timeZone
            )
            let resolvedComponents = calendar.dateComponents(
                [.era, .year, .month, .day],
                from: resolvedDate,
                locationData: locationData
            )
            guard let resolvedMonth = resolvedComponents.month,
                  let resolvedDay = resolvedComponents.day else {
                return nil
            }

            specification.era = resolvedComponents.era
            specification.year = resolvedComponents.year
            specification.month = resolvedMonth
            specification.day = resolvedDay
            specification.miscellaneous = nil
            specification.offsetDays = nil
            return specification
        }

        guard let resolvedStartDateSpecification = resolvingEasterOffset(in: startDateSpecification) else {
            return (false, nil, nil)
        }
        startDateSpecification = resolvedStartDateSpecification
        if let currentEndDateSpecification = endDateSpecification {
            guard let resolvedEndDateSpecification = resolvingEasterOffset(in: currentEndDateSpecification) else {
                return (false, nil, nil)
            }
            endDateSpecification = resolvedEndDateSpecification
        }

        // A recurring event whose end month precedes its start month spans a year boundary.
        let boundaryStartMonth = startDateSpecification.month ?? -1
        let boundaryEndMonth = endDateSpecification?.month ?? boundaryStartMonth
        let crossesYearBoundary = boundaryEndMonth < boundaryStartMonth

        if crossesYearBoundary {
            let componentsMonth = components.month ?? 0
            if boundaryStartMonth <= componentsMonth {
                startDateSpecification.era = components.era
                startDateSpecification.year = components.year
                endDateSpecification?.era = components.era
                endDateSpecification?.year = components.year.map { $0 + 1 }
            } else if componentsMonth <= boundaryEndMonth {
                startDateSpecification.era = components.era
                startDateSpecification.year = components.year.map { $0 - 1 }
                endDateSpecification?.era = components.era
                endDateSpecification?.year = components.year
            } else {
                return NO_MATCH
            }
        }

        // Elimination based on era and year
        let dateEY: Array<Int?>      = components.EY
        let startDateEY: Array<Int?> = startDateSpecification.EY
        let endDateEY: Array<Int?>   = endDateSpecification?.EY ?? startDateEY
        let withinEY: Bool               = dateEY.isWithin(start: startDateEY,end: endDateEY)
        if !withinEY {
            return NO_MATCH
        }
        
        // Elimination based on month
        let startMonth        = startDateSpecification.month ?? -1
        let startThroughMonth = startDateSpecification.throughMonth
        
        let endMonth          = endDateSpecification?.month
        let endThroughMonth   = endDateSpecification?.throughMonth

        let componentsMonth = components.month ?? 0
        if crossesYearBoundary {
            if componentsMonth < startMonth && componentsMonth > (endThroughMonth ?? boundaryEndMonth) {
                return NO_MATCH
            }
        } else if componentsMonth < startMonth || (endThroughMonth ?? endMonth ?? 1000000) < componentsMonth {
            return NO_MATCH
        }
        
        let dateEYMD: Array<Int?>      = components.EYMD
        var startDateEYMD: Array<Int?> = startDateSpecification.EYMD
        var endDateEYMD: Array<Int?>   = endDateSpecification?.EYMD ?? startDateEYMD

        // NOTE:  Month/day of week/occurrence of weekday events go awry here
//        guard let startDay   = startDateSpecification.day else { return NO_MATCH }
        let startDay            = startDateSpecification.day
        let startThroughDay     = startDateSpecification.throughDay
        let startWeekday        = startDateSpecification.weekdays?[0].rawValue
        
        let endDay            = (endDateSpecification?.day) ?? startDay
        let endThroughDay     = endDateSpecification?.throughDay
        let endWeekday        = endDateSpecification?.weekdays?[0].rawValue
        
        lazy var daysPerWeek = {
            if calendar is ASACalendarWithWeeks {
                return (calendar as! ASACalendarWithWeeks).daysPerWeek
            }
            
            return 1
        }()
        
        if startDateEYMD[0] == nil {
            startDateEYMD[0] = components.era
        }
        if startDateEYMD[1] == nil {
            startDateEYMD[1] = components.year
        }
        if endDateEYMD[0] == nil {
            endDateEYMD[0] = components.era
        }
        if endDateEYMD[1] == nil {
            endDateEYMD[1] = components.year
        }
        
        if startThroughDay != nil {
            assert(startWeekday != nil)
            let (month, day) = rangedMonthAndDayForWeekday(components: components, daysPerWeek: daysPerWeek, era: startDateEYMD[0], year: startDateEYMD[1], descriptionMonth: startMonth, descriptionThroughMonth: startThroughMonth, descriptionDay: startDay!, descriptionThroughDay: startThroughDay!, descriptionWeekday: startWeekday!)
            guard day != nil else { return NO_MATCH  }
            startDateEYMD[2] = month
            startDateEYMD[3] = day
        }
                
        let durDays = startDateSpecification.durationInDays
        if durDays != nil {
            endDateEYMD[3] = startDateEYMD[3]! + durDays! - 1
        } else if endThroughDay != nil {
            assert(endWeekday != nil)
            assert(endMonth != nil)
            let (month, day) = rangedMonthAndDayForWeekday(components: components, daysPerWeek: daysPerWeek, era: endDateEYMD[0], year: endDateEYMD[1], descriptionMonth: endMonth!, descriptionThroughMonth: endThroughMonth, descriptionDay: endDay!, descriptionThroughDay: endThroughDay!, descriptionWeekday: endWeekday!)
            guard day != nil else { return NO_MATCH  }
            endDateEYMD[2] = month
            endDateEYMD[3] = day
        } else if let endDateSpecification,
                  let recurrence = endDateSpecification.recurrence,
                  let weekdays = endDateSpecification.weekdays,
                  let era = endDateEYMD[0],
                  let year = endDateEYMD[1],
                  let month = endMonth {
            let monthStart = ASADateComponents(calendar: calendar, locationData: components.locationData, era: era, year: year, month: month, day: 1)
            guard let monthStartDate = monthStart.date,
                  let daysInMonth = calendar.daysInMonth(for: monthStartDate, locationData: components.locationData) else {
                return NO_MATCH
            }

            var matchingDay: Int?
            for day in 1...daysInMonth {
                let candidate = ASADateComponents(calendar: calendar, locationData: components.locationData, era: era, year: year, month: month, day: day)
                guard let candidateDate = candidate.date else { continue }
                let candidateWeekday = calendar.dateComponents([.weekday], from: candidateDate, locationData: components.locationData).weekday
                guard candidateWeekday?.matches(weekdays: weekdays) == true,
                      day.matches(recurrence: recurrence, lengthOfWeek: daysPerWeek, lengthOfMonth: daysInMonth) else {
                    continue
                }
                matchingDay = day
                break
            }

            guard let matchingDay else { return NO_MATCH }
            endDateEYMD[3] = matchingDay
        }

//        let startDateEYMD: Array<Int?> = startDateSpecification.EYMD(componentsDay: components.day ?? 0, componentsWeekday: components.weekday ?? 0, calendar: calendar, locationData: locationData)
//        let endDateEYMD: Array<Int?>   = endDateSpecification!.EYMD(componentsDay: components.day ?? 0, componentsWeekday: components.weekday ?? 0, calendar: calendar, locationData: locationData)
        let within: Bool               = dateEYMD.isWithin(start: startDateEYMD,end: endDateEYMD)
        
        if !within {
            return NO_MATCH
        }
        
        let (filledInStartDateEYMD, filledInEndDateEYMD) = dateEYMD.fillInFor(start: startDateEYMD,end: endDateEYMD)
        
        let filledInStartDateSpecification = startDateSpecification.fillIn(EYMD: filledInStartDateEYMD)
        
        let filledInEndDateSpecification = (endDateSpecification ?? startDateSpecification).fillIn(EYMD: filledInEndDateEYMD)
        
        //        assert(filledInStartDateSpecification != nil)
        //        assert(filledInEndDateSpecification != nil)
        return (true, filledInStartDateSpecification, filledInEndDateSpecification)
    } // func matchMultiDay(components: ASADateComponents, startDateSpecification: ASADateSpecification, endDateSpecification: ASADateSpecification?) -> (matches: Bool, startDateSpecification: ASADateSpecification?, endDateSpecification: ASADateSpecification?)
    
    fileprivate func matchMultiDay(components: ASADateComponents, startDateSpecification: ASADateSpecification, endDateSpecification: ASADateSpecification?, calendar: ASACalendar, date: Date, locationData: ASALocation, type: ASAEventSpecificationType) -> ASAMatchResult {
        let (matches, tweakedStartDateSpecification, tweakedEndDateSpecification) = matchMultiDay(components: components, startDateSpecification: startDateSpecification, endDateSpecification: endDateSpecification)
        if !matches {
            return MATCH_FAILURE
        }
        
        let eventStartDate = tweakedStartDateSpecification!.date(dateComponents: components, calendar: calendar, isEndDate: false, baseDate: date, type: type)
        if eventStartDate == nil {
            return MATCH_FAILURE
        }
        let eventEndDate = tweakedEndDateSpecification!.date(dateComponents: components, calendar: calendar, isEndDate: true, baseDate: date, type: type)
        if eventEndDate == nil {
            return MATCH_FAILURE
        }
        guard let tweakedStartDateSpecification = tweakedStartDateSpecification else {
            return MATCH_FAILURE
        }
        guard let tweakedEndDateSpecification = tweakedEndDateSpecification else {
            return MATCH_FAILURE
        }
        
        let eventStartComponents = calendar.dateComponents([.era, .year, .month, .day, .weekday], from: eventStartDate!, locationData: locationData)
        let eventEndComponents = calendar.dateComponents([.era, .year, .month, .day, .weekday], from: eventEndDate!, locationData: locationData)
        
        if !self.matchYearSupplemental(date: eventStartDate!, components: eventStartComponents, dateSpecification: tweakedStartDateSpecification, calendar: calendar) {
            return MATCH_FAILURE
        }
        
        if !self.matchYearSupplemental(date: eventEndDate!, components: eventEndComponents, dateSpecification: tweakedEndDateSpecification, calendar: calendar) {
            return MATCH_FAILURE
        }
        
        if !self.matchMonthSupplemental(date: eventStartDate!, components: eventStartComponents, dateSpecification: tweakedStartDateSpecification, calendar: calendar) {
            return MATCH_FAILURE
        }
        
        if !self.matchMonthSupplemental(date: eventEndDate!, components: eventEndComponents, dateSpecification: tweakedEndDateSpecification, calendar: calendar) {
            return MATCH_FAILURE
        }
        
        let dateStartOfDay = calendar.startOfDay(for: date, locationData: locationData)
        let dateEndOfDay = calendar.startOfNextDay(date: date, locationData: locationData)
        
        if eventStartDate == eventEndDate && eventStartDate == dateStartOfDay {
            return ASAMatchResult(matches: true, startDate: eventStartDate, endDate: eventEndDate, cycle: nil, dayInCycle: nil)
        }
        
        if dateEndOfDay <= eventStartDate! {
            return MATCH_FAILURE
        }
        
        if dateStartOfDay >= eventEndDate! {
            return MATCH_FAILURE
        }
        
        return ASAMatchResult(matches: true, startDate: eventStartDate, endDate: eventEndDate, cycle: nil, dayInCycle: nil)
    } // func matchMultiDay(components: ASADateComponents, startDateSpecification: ASADateSpecification, endDateSpecification: ASADateSpecification?, calendar: ASACalendar, date: Date, locationData: ASALocation) -> ASAMatchResult
    
    fileprivate func matchPoint(date: Date, calendar: ASACalendar, locationData: ASALocation, eventSpecification: ASAEventSpecification, components: ASADateComponents, startOfDay: Date, startOfNextDay: Date, tweakedDateSpecification: ASADateSpecification, previousSunset: Date, nightHourLength: TimeInterval, sunrise: Date, hourLength: TimeInterval, previousOtherDusk: Date, otherNightHourLength: TimeInterval, otherDawn: Date, otherHourLength: TimeInterval, dateMJD: Int, type: ASAEventSpecificationType) -> ASAMatchResult {
        let dateSpecification = eventSpecification.startDateSpecification
        
        let genericMatch = matchOneDayOrLess(date: date, calendar: calendar, locationData: locationData, dateSpecification: dateSpecification, components: components, startOfDay: startOfDay, startOfNextDay: startOfNextDay, dateMJD: dateMJD)
        if !genericMatch.matches {
            return MATCH_FAILURE
        }
        
        switch dateSpecification.pointEventType ?? .generic {
        case .generic:
            if dateSpecification.hour != nil {
                var filledInDateComponents = components
                filledInDateComponents.hour = dateSpecification.hour
                filledInDateComponents.minute = dateSpecification.minute
                filledInDateComponents.second = dateSpecification.second
                filledInDateComponents.nanosecond = dateSpecification.nanosecond
                let date = calendar.date(dateComponents: filledInDateComponents)
                return ASAMatchResult(matches: true, startDate: date, endDate: date, cycle: nil, dayInCycle: nil)
            }
            return genericMatch
            
        case .twilightRising, .twilightSetting:
            guard let degreesBelowHorizon = dateSpecification.degreesBelowHorizon else { return MATCH_FAILURE }
            let rising = dateSpecification.pointEventType == .twilightRising
            let offset = dateSpecification.offset ?? 0.0
            return matchTwilight(startOfDay: startOfDay, startOfNextDay: startOfNextDay, degreesBelowHorizon: degreesBelowHorizon, rising: rising, offset: offset, locationData: locationData)
            
        case .ishaMWL, .ishaISNA, .ishaEgypt, .ishaJafari, .ishaMakkah, .ishaTehran, .ishaKarachi, .maghribMWL, .maghribISNA, .maghribEgypt, .maghribJafari, .maghribMakkah, .maghribTehran, .maghribKarachi, .asrHanafiMWL, .asrShafiiMWL, .asrHanafiISNA, .asrShafiiISNA, .asrHanafiEgypt, .asrShafiiEgypt, .asrHanafiJafari, .asrHanafiMakkah, .asrHanafiTehran, .asrShafiiJafari, .asrShafiiMakkah, .asrShafiiTehran, .asrHanafiKarachi, .asrShafiiKarachi, .dhuhrMWL, .dhuhrISNA, .dhuhrEgypt, .dhuhrJafari, .dhuhrMakkah, .dhuhrTehran, .dhuhrKarachi, .fajrMWL, .fajrISNA, .fajrEgypt, .fajrJafari, .fajrMakkah, .fajrTehran, .fajrKarachi, .ishaMWLMidnight, .ishaISNAMidnight, .ishaEgyptMidnight, .ishaJafariMidnight, .ishaMakkahMidnight, .ishaTehranMidnight, .ishaKarachiMidnight, .maghribMWLMidnight, .maghribISNAMidnight, .maghribEgyptMidnight, .maghribJafariMidnight, .maghribMakkahMidnight, .maghribTehranMidnight, .maghribKarachiMidnight, .asrHanafiMWLMidnight, .asrShafiiMWLMidnight, .asrHanafiISNAMidnight, .asrShafiiISNAMidnight, .asrHanafiEgyptMidnight, .asrShafiiEgyptMidnight, .asrHanafiJafariMidnight, .asrHanafiMakkahMidnight, .asrHanafiTehranMidnight, .asrShafiiJafariMidnight, .asrShafiiMakkahMidnight, .asrShafiiTehranMidnight, .asrHanafiKarachiMidnight, .asrShafiiKarachiMidnight, .dhuhrMWLMidnight, .dhuhrISNAMidnight, .dhuhrEgyptMidnight, .dhuhrJafariMidnight, .dhuhrMakkahMidnight, .dhuhrTehranMidnight, .dhuhrKarachiMidnight, .fajrMWLMidnight, .fajrISNAMidnight, .fajrEgyptMidnight, .fajrJafariMidnight, .fajrMakkahMidnight, .fajrTehranMidnight, .fajrKarachiMidnight, .ishaMWLOneSeventh, .ishaISNAOneSeventh, .ishaEgyptOneSeventh, .ishaJafariOneSeventh, .ishaMakkahOneSeventh, .ishaTehranOneSeventh, .ishaKarachiOneSeventh, .maghribMWLOneSeventh, .maghribISNAOneSeventh, .maghribEgyptOneSeventh, .maghribJafariOneSeventh, .maghribMakkahOneSeventh, .maghribTehranOneSeventh, .maghribKarachiOneSeventh, .asrHanafiMWLOneSeventh, .asrShafiiMWLOneSeventh, .asrHanafiISNAOneSeventh, .asrShafiiISNAOneSeventh, .asrHanafiEgyptOneSeventh, .asrShafiiEgyptOneSeventh, .asrHanafiJafariOneSeventh, .asrHanafiMakkahOneSeventh, .asrHanafiTehranOneSeventh, .asrShafiiJafariOneSeventh, .asrShafiiMakkahOneSeventh, .asrShafiiTehranOneSeventh, .asrHanafiKarachiOneSeventh, .asrShafiiKarachiOneSeventh, .dhuhrMWLOneSeventh, .dhuhrISNAOneSeventh, .dhuhrEgyptOneSeventh, .dhuhrJafariOneSeventh, .dhuhrMakkahOneSeventh, .dhuhrTehranOneSeventh, .dhuhrKarachiOneSeventh, .fajrMWLOneSeventh, .fajrISNAOneSeventh, .fajrEgyptOneSeventh, .fajrJafariOneSeventh, .fajrMakkahOneSeventh, .fajrTehranOneSeventh, .fajrKarachiOneSeventh, .ishaMWLAngleBased, .ishaISNAAngleBased, .ishaEgyptAngleBased, .ishaJafariAngleBased, .ishaMakkahAngleBased, .ishaTehranAngleBased, .ishaKarachiAngleBased, .maghribMWLAngleBased, .maghribISNAAngleBased, .maghribEgyptAngleBased, .maghribJafariAngleBased, .maghribMakkahAngleBased, .maghribTehranAngleBased, .maghribKarachiAngleBased, .asrHanafiMWLAngleBased, .asrShafiiMWLAngleBased, .asrHanafiISNAAngleBased, .asrShafiiISNAAngleBased, .asrHanafiEgyptAngleBased, .asrShafiiEgyptAngleBased, .asrHanafiJafariAngleBased, .asrHanafiMakkahAngleBased, .asrHanafiTehranAngleBased, .asrShafiiJafariAngleBased, .asrShafiiMakkahAngleBased, .asrShafiiTehranAngleBased, .asrHanafiKarachiAngleBased, .asrShafiiKarachiAngleBased, .dhuhrMWLAngleBased, .dhuhrISNAAngleBased, .dhuhrEgyptAngleBased, .dhuhrJafariAngleBased, .dhuhrMakkahAngleBased, .dhuhrTehranAngleBased, .dhuhrKarachiAngleBased, .fajrMWLAngleBased, .fajrISNAAngleBased, .fajrEgyptAngleBased, .fajrJafariAngleBased, .fajrMakkahAngleBased, .fajrTehranAngleBased, .fajrKarachiAngleBased:
            return matchIslamicPrayerTime(tweakedStartDateSpecification: tweakedDateSpecification, date: date, locationData: locationData)
            
        case .rise, .set:
            guard let body = dateSpecification.body else { return MATCH_FAILURE }
            return matchRiseOrSet(type: dateSpecification.pointEventType!, startOfDay: startOfDay, startOfNextDay: startOfNextDay, body: body, locationData: locationData)
        case .solarTimeSunriseSunset, .solarTimeDawn72MinutesDusk72Minutes:
            let (startDate, endDate) = solarStartAndEndDates(eventSpecification: eventSpecification, appropriateCalendar: calendar, date: date, locationData: locationData, previousSunset: previousSunset, nightHourLength: nightHourLength, sunrise: sunrise, hourLength: hourLength, previousOtherDusk: previousOtherDusk, otherNightHourLength: otherNightHourLength, otherDawn: otherDawn, otherHourLength: otherHourLength, startOfDay: startOfDay, startOfNextDay: startOfNextDay, type: type)
            return ASAMatchResult(matches: true, startDate: startDate!, endDate: endDate!, cycle: nil, dayInCycle: nil)
        } // switch dateSpecification.pointEventType ?? .generic
    } // func matchPoint(date: Date, calendar: ASACalendar, locationData: ASALocation, dateSpecification: ASADateSpecification, components: ASADateComponents, startOfDay: Date, startOfNextDay: Date) -> ASAMatchResult
    
    fileprivate func matchSpan(components: ASADateComponents, startDateSpecification: ASADateSpecification, endDateSpecification: ASADateSpecification?, calendar: ASACalendar, date: Date, type: ASAEventSpecificationType) -> ASAMatchResult {
        let (matches, filledInStartDateSpecification, filledInEndDateSpecification) = matchMultiDay(components: components, startDateSpecification: startDateSpecification, endDateSpecification: endDateSpecification)
        if !matches {
            return MATCH_FAILURE
        }
        assert(filledInStartDateSpecification != nil)
        assert(filledInEndDateSpecification != nil)
        
        let startDate = filledInStartDateSpecification!.date(dateComponents: components, calendar: calendar, isEndDate: false, baseDate: date, type: type)
        if startDate == nil {
            debugPrint(#file, #function, "Invalid start date specification:", filledInStartDateSpecification as Any)
            return MATCH_FAILURE
        }
        var endDate = filledInEndDateSpecification!.date(dateComponents: components, calendar: calendar, isEndDate: false, baseDate: date, type: type)
        
        let startDateComponents = calendar.dateComponents([.weekday], from: startDate!, locationData: components.locationData)
        let endDateComponents = calendar.dateComponents([.weekday], from: endDate!, locationData: components.locationData)
        let matchingStartDateWeekDay = startDateComponents.weekday!.matches(weekdays: startDateSpecification.weekdays)
        let matchingEndDateWeekDay = endDateComponents.weekday!.matches(weekdays: endDateSpecification!.weekdays)
        if !matchingStartDateWeekDay {
            return MATCH_FAILURE
        }
        
        if !matchingEndDateWeekDay {
            let locationData = components.locationData
            let newRawEndDate = calendar.startOfNextDay(date: startDate!, locationData: locationData)
            let newRawEndDateComponents = calendar.dateComponents([.era, .year, .month, .day], from: newRawEndDate, locationData: locationData)
            var newFilledInEndDateSpecification = endDateSpecification
            newFilledInEndDateSpecification?.era = newRawEndDateComponents.era
            newFilledInEndDateSpecification?.year = newRawEndDateComponents.year
            newFilledInEndDateSpecification?.month = newRawEndDateComponents.month
            newFilledInEndDateSpecification?.day = newRawEndDateComponents.day
            endDate = newFilledInEndDateSpecification!.date(dateComponents: components, calendar: calendar, isEndDate: false, baseDate: date, type: type)
        }
        if endDate == nil {
            return MATCH_FAILURE
        }
        return ASAMatchResult(matches: true, startDate: startDate, endDate: endDate, cycle: nil, dayInCycle: nil)
    }
    
    // NOTE:  May need updating to support new date specification types!
    func match(date:  Date, calendar:  ASACalendar, locationData:  ASALocation, eventSpecification: ASAEventSpecification, components: ASADateComponents, startOfDay:  Date, startOfNextDay:  Date, previousSunset: Date, nightHourLength: TimeInterval, sunrise: Date, hourLength: TimeInterval, previousOtherDusk: Date, otherNightHourLength: TimeInterval, otherDawn: Date, otherHourLength: TimeInterval, type: ASAEventSpecificationType) -> ASAMatchResult {
        let startDateSpecification = eventSpecification.startDateSpecification
        let endDateSpecification = eventSpecification.endDateSpecification
        let firstDateSpecification = eventSpecification.firstDateSpecification
        let tweakedStartDateSpecification = self.tweak(dateSpecification: startDateSpecification, date: date, calendar: calendar, templateDateComponents: components)
        let timeZone = locationData.timeZone
        let dateMJD = date.localModifiedJulianDay(timeZone: timeZone)
        
        // Check whether the event is before the first occurrence
        if firstDateSpecification != nil {
//            if eventSpecification.inherits == "Canadian Environment Week" {
//                debugPrint("Foo date \(date)")
//                debugPrint("Foo first \(firstDateSpecification!.EYMD) self \(tweakedStartDateSpecification.EYMD)")
//            }
            let start = tweakedStartDateSpecification.EYMD
            let first = firstDateSpecification!.EYMD
            
            if start.isBefore(first: first) {
//                debugPrint("Foo match failure first")
                return MATCH_FAILURE
            }
        }
        
        // Check whether the event is after the last occurrence
        let lastDateSpecification = eventSpecification.lastDateSpecification
        if lastDateSpecification != nil {
//            if eventSpecification.inherits == "Canadian Environment Week" {
//                debugPrint("Foo date \(date)")
//                debugPrint("Foo last \(lastDateSpecification!.EYMD) self \(tweakedStartDateSpecification.EYMD)")
//            }
            let start = tweakedStartDateSpecification.EYMD
            let last = lastDateSpecification!.EYMD
            
            if start.isAfter(last: last) {
//                debugPrint("Foo match failure last")
                return MATCH_FAILURE
            }
        }
        
        let dateSpecificationType: ASAEventSpecificationType = eventSpecification.type
        
        switch dateSpecificationType {
        case .multiYear:
            // Multi-year events
            return matchMultiYear(endDateSpecification: endDateSpecification, components: components, startDateSpecification: startDateSpecification, calendar: calendar, date: date, type: type)
            
        case .oneYear:
            // One-year events
            assert(endDateSpecification == nil)
            return matchOneYear(date: date, calendar: calendar, locationData: locationData, tweakedStartDateSpecification: tweakedStartDateSpecification, components: components, type: type)
            
        case .multiMonth:
            // Multi-month events
            guard let nonOptionalEndDateSpecification = endDateSpecification
            else {
                return MATCH_FAILURE
            }
            return matchMultiMonth(startDateSpecification: startDateSpecification, endDateSpecification: nonOptionalEndDateSpecification, date: date, calendar: calendar, locationData: locationData, components: components, type: type)
            
        case .oneMonth:
            // One-month events
            assert(endDateSpecification == nil)
            return matchOneMonth(date: date, calendar: calendar, locationData: locationData, tweakedStartDateSpecification: tweakedStartDateSpecification, components: components, type: type)
            
        case .oneWeek:
            // One-week events
            assert(endDateSpecification == nil)
            return matchOneWeek(date: date, calendar: calendar, locationData: locationData, tweakedStartDateSpecification: tweakedStartDateSpecification, components: components, type: type)
            
        case .multiDay:
            // Multi-day events
            
            // ⬇️ Use to debug multi-day events
            // As of this writing, weeks longer than one week are not shown by default.  In some cases, that is the problem.
//            if eventSpecification.titles?["en"] == "March Madness" {
//                debugPrint("Foo")
//            }
            
            let matchesMultiDay = matchMultiDay(components: components, startDateSpecification: startDateSpecification, endDateSpecification: endDateSpecification, calendar: calendar, date: date, locationData: locationData, type: type)
            return matchesMultiDay
            
        case .oneDay:
            // One-day events
            let matchesDay = matchOneDayOrLess(date: date, calendar: calendar, locationData: locationData, dateSpecification: tweakedStartDateSpecification, components: components, startOfDay: startOfDay, startOfNextDay: startOfNextDay, dateMJD: dateMJD)
            if !matchesDay.matches {
                return MATCH_FAILURE
            }
            
            // Weird bug-squashing condition
            if startOfNextDay.timeIntervalSince(startOfDay) < 23.0 * Date.SECONDS_PER_HOUR {
                return MATCH_FAILURE
            }
            
            return ASAMatchResult(matches: true, startDate: startOfDay, endDate: startOfNextDay, cycle: nil, dayInCycle: nil)
            
        case .point:
            // Point events
            let matchesDay = matchPoint(date: date, calendar: calendar, locationData: locationData, eventSpecification: eventSpecification, components: components, startOfDay: startOfDay, startOfNextDay: startOfNextDay, tweakedDateSpecification: tweakedStartDateSpecification, previousSunset: previousSunset, nightHourLength: nightHourLength, sunrise: sunrise, hourLength: hourLength, previousOtherDusk: previousOtherDusk, otherNightHourLength: otherNightHourLength, otherDawn: otherDawn, otherHourLength: otherHourLength, dateMJD: dateMJD, type: type)
            if !matchesDay.matches {
                return MATCH_FAILURE
            } else {
                return ASAMatchResult(matches: true, startDate: matchesDay.startDate!, endDate: matchesDay.endDate!, cycle: nil, dayInCycle: nil)
            }
            
        case .span:
//            if eventSpecification.inherits == "Hour of the Sun" && eventSpecification.startDateSpecification.solarHours == 3.0 && eventSpecification.startDateSpecification.dayHalf == .night {
//                debugPrint("Foo")
//            }
            return matchSpan(components: components, startDateSpecification: startDateSpecification, endDateSpecification: endDateSpecification, calendar: calendar, date: date, type: type)
        case .cycle:
            // A cycle has an event for every day
            let locationData = components.locationData
            let timeZone: TimeZone = locationData.timeZone
            
            let era   = startDateSpecification.era
            let year  = startDateSpecification.year
            let month = startDateSpecification.month
            let day   =  startDateSpecification.day
            let recurrenceDays = startDateSpecification.recurrenceDays
            guard let era, let year, let month, let day, let recurrenceDays else { return MATCH_FAILURE }
            let firstDateComponents = ASADateComponents(calendar: calendar, locationData: locationData, era: era, year: year, month: month, day: day)
            let firstDate = firstDateComponents.date
            let firstMJD = firstDate!.localModifiedJulianDay(timeZone: timeZone)
            let dateMJD = date.localModifiedJulianDay(timeZone: timeZone)
            let (dayInCycle, cycleNumber) = dayAndCycle(mjd: dateMJD, cycleStartMJD: firstMJD, cycleLength: recurrenceDays)
            return ASAMatchResult(matches: true, startDate: startOfDay, endDate: startOfNextDay, cycle: cycleNumber, dayInCycle: dayInCycle)
        } // switch startDateSpecificationType
    } // func match(date:  Date, calendar:  ASACalendar, locationData:  ASALocation, startDateSpecification:  ASADateSpecification, endDateSpecification:  ASADateSpecification?, components: ASADateComponents, startOfDay:  Date, startOfNextDay:  Date, firstDateSpecification: ASADateSpecification?) -> ASAMatchResult
    
    func matchYearSupplemental(date:  Date, components:  ASADateComponents, dateSpecification:  ASADateSpecification, calendar:  ASACalendar) -> Bool {
        lazy var numberOfDaysInYear = calendar.daysInYear(for: date, locationData: components.locationData)!

        if dateSpecification.lengthsOfYear != nil {
            //            debugPrint(#file, #function, rangeOfDaysInYear as Any, numberOfDaysInYear as Any)
            if !numberOfDaysInYear.matches(values: dateSpecification.lengthsOfYear) {
                return false
            }
        }
        
        if dateSpecification.dayOfYear != nil {
            let dayOfYear = calendar.ordinality(of: .day, in: .year, for: date, locationData: components.locationData)
            if dayOfYear == nil {
                return false
            }

            let effectiveDayOfYear: Int = {
                let dayOfYearNonoptional = dateSpecification.dayOfYear!

                if dayOfYearNonoptional < 0 {
                    return numberOfDaysInYear + dayOfYearNonoptional + 1
                }

                return dayOfYearNonoptional
            }()

            if !dayOfYear!.matches(value: effectiveDayOfYear) {
                return false
            }
        }
        
        if dateSpecification.yearDivisor != nil && dateSpecification.yearRemainder != nil {
            let year = components.year
            let (_, remainder) = year!.quotientAndRemainder(dividingBy:  dateSpecification.yearDivisor!)
            if !remainder.matches(value: dateSpecification.yearRemainder) {
                return false
            }
        }
        
        return true
    } // func matchYearSupplemental(date:  Date, components:  ASADateComponents, dateSpecification:  ASADateSpecification, calendar:  ASACalendar) -> Bool
    
    func matchMonthSupplemental(date:  Date, components:  ASADateComponents, dateSpecification:  ASADateSpecification, calendar:  ASACalendar) -> Bool {
        if dateSpecification.lengthsOfMonth != nil {
            let numberOfDaysInMonth = calendar.daysInMonth(for: date, locationData: components.locationData)!
          if !numberOfDaysInMonth.matches(values: dateSpecification.lengthsOfMonth) {
                return false
            }
        }
        
        return true
    } // func matchMonthSupplemental(date:  Date, components:  ASADateComponents, dateSpecification:  ASADateSpecification, calendar:  ASACalendar) -> Bool
    
    func matchOneYear(date:  Date, calendar:  ASACalendar, locationData:  ASALocation, dateSpecification:  ASADateSpecification, components: ASADateComponents) -> Bool {
        let supportsEra: Bool = calendar.supports(calendarComponent: .era)
        if supportsEra {
            if !(components.era?.matches(value: dateSpecification.era) ?? false) {
                return false
            }
        }
        
        let supportsYear: Bool = calendar.supports(calendarComponent: .year)
        if supportsYear {
            if !(components.year?.matches(value: dateSpecification.year) ?? false) {
                return false
            }
            
            if !self.matchYearSupplemental(date: date, components: components, dateSpecification: dateSpecification, calendar: calendar) {
                return false
            }
        }
        
        return true
    } // func matchOneYear(date:  Date, calendar:  ASACalendar, locationData:  ASALocation, dateSpecification:  ASADateSpecification, components: ASADateComponents) -> Bool
    
    func matchOneMonth(date:  Date, calendar:  ASACalendar, locationData:  ASALocation, dateSpecification:  ASADateSpecification, components: ASADateComponents) -> Bool {
        if !matchOneYear(date: date, calendar: calendar, locationData: locationData, dateSpecification: dateSpecification, components: components) {
            return false
        }
        
        let supportsMonth: Bool = calendar.supports(calendarComponent: .month)
        if supportsMonth {
            if !(components.month?.matches(value: dateSpecification.month) ?? false) {
                return false
            }
            
            if !self.matchMonthSupplemental(date: date, components: components, dateSpecification: dateSpecification, calendar: calendar) {
                return false
            }
        }
        
        return true
    } // func matchOneMonth(date:  Date, calendar:  ASACalendar, locationData:  ASALocation, dateSpecification:  ASADateSpecification, components: ASADateComponents) -> Bool
    
    /// I asked ChatGPT: “Hello. I am trying to write code to do scheduling of cyclical events. Please write a function in swift that takes a modified Julian day number, the modified Julian Day number of the first day of the first cycle, and the number of days into cycle and then it returns which day in the cycle it is.”  This is what it returned after asking for some further modification for returning the cycle number as well.
    func dayAndCycle(mjd: Int, cycleStartMJD: Int, cycleLength: Int) -> (dayInCycle: Int, cycleNumber: Int) {
        // Calculate the number of days since the cycle started
        let daysSinceCycleStart = mjd - cycleStartMJD
        
        // Calculate which day in the cycle it is
        let dayInCycle = (daysSinceCycleStart % cycleLength + cycleLength) % cycleLength
        
        // Calculate which cycle it is
        let cycleNumber = (daysSinceCycleStart / cycleLength) + 1
        
        // Return 1-based day in the cycle and the cycle number
        return (dayInCycle + 1, cycleNumber)
    } // func dayAndCycle(mjd: Int, cycleStartMJD: Int, cycleLength: Int) -> (dayInCycle: Int, cycleNumber: Int)
    
    func matchOneDayOrLess(date: Date, calendar: ASACalendar, locationData: ASALocation, dateSpecification: ASADateSpecification, components: ASADateComponents, startOfDay: Date, startOfNextDay: Date, dateMJD: Int) -> ASAMatchResult {
        let miscellaneous = dateSpecification.miscellaneous
        
        if miscellaneous.isMoonPhase && dateSpecification.month != nil && dateSpecification.day != nil && dateSpecification.recurrence != nil {
            let matchesAndStartAndEndDates = matchMoonPhaseRecurrence(dateSpecification: dateSpecification, components: components, startOfDay: startOfDay, startOfNextDay: startOfNextDay)
            if !matchesAndStartAndEndDates.matches {
                return MATCH_FAILURE
            } else {
                let start = matchesAndStartAndEndDates.startDate!
                let end = matchesAndStartAndEndDates.endDate!
                return ASAMatchResult(matches: true, startDate: start, endDate: end, cycle: nil, dayInCycle: nil)
            }
        }
        
        let recurrenceDays = dateSpecification.recurrenceDays
        if recurrenceDays != nil {
            let locationData = components.locationData
            let timeZone: TimeZone = locationData.timeZone
            
            let era   = dateSpecification.era
            let year  = dateSpecification.year
            let month = dateSpecification.month
            let day   =  dateSpecification.day
            guard let era, let year, let month, let day else { return MATCH_FAILURE }
            let firstDateComponents = ASADateComponents(calendar: calendar, locationData: locationData, era: era, year: year, month: month, day: day)
            let firstDate = firstDateComponents.date
            let firstMJD = firstDate!.localModifiedJulianDay(timeZone: timeZone)
            let dateMJD = date.localModifiedJulianDay(timeZone: timeZone)
            let (dayInCycle, _) = dayAndCycle(mjd: dateMJD, cycleStartMJD: firstMJD, cycleLength: recurrenceDays!)
            if dayInCycle != 1 {
                return MATCH_FAILURE
            } else {
                return ASAMatchResult(matches: true, startDate: startOfDay, endDate: startOfNextDay, cycle: nil, dayInCycle: nil)
            }
        }
        
        var start = startOfDay
        var end = startOfNextDay
        
        let offsetDays = dateSpecification.offsetDays ?? 0
        if offsetDays != 0 && miscellaneous.isNone {
            let specifiedEra = dateSpecification.era ?? components.era
            let specifiedYear = dateSpecification.year ?? components.year
            let specifiedMonth = dateSpecification.month ?? components.month
            let specifiedDay = dateSpecification.day ?? components.day
            let specifiedComponents = ASADateComponents(calendar: calendar, locationData: locationData, era: specifiedEra, year: specifiedYear, month: specifiedMonth, day: specifiedDay)
            let unoffsetDate = specifiedComponents.date
            let unoffsetMJD = unoffsetDate!.localModifiedJulianDay(timeZone: locationData.timeZone)
            let offsetMJD = unoffsetMJD + offsetDays
            if dateMJD != offsetMJD {
                return MATCH_FAILURE
            }
        } else {
            // offsetDays == 0
            if dateSpecification.throughMonth == nil {
                let matchesMonth: Bool = matchOneMonth(date: date, calendar: calendar, locationData: locationData, dateSpecification: dateSpecification, components: components)
                if !matchesMonth {
                    return MATCH_FAILURE
                }
            }
            
            let supportsDay: Bool = calendar.supports(calendarComponent: .day)
            if supportsDay {
                // TODO:  Probably should add in day of full week of month support
                let dateSpecificationDay = dateSpecification.day
                if dateSpecificationDay != nil {
                    let componentsDay = components.day!
                    
                    // Check specified day of month
                    
                    let dateSpecificationThroughDay = dateSpecification.throughDay
                    if dateSpecificationThroughDay == nil {
                        if !(componentsDay.matches(value: dateSpecificationDay!) ) {
                            return MATCH_FAILURE
                        }
                    } else {
                        // Check specified day of month in range that crosses month boundary
                        let dateSpecificationMonth = dateSpecification.month
                        let dateSpecificationThroughMonth = dateSpecification.throughMonth
                        let componentsMonth = components.month
                        if componentsMonth != nil && dateSpecificationMonth != nil && dateSpecificationThroughMonth != nil {
                            let startMD = [dateSpecificationMonth, dateSpecificationDay]
                            let endMD = [dateSpecificationThroughMonth, dateSpecificationThroughDay]
                            let componentsMD = [componentsMonth, componentsDay]
                            if !componentsMD.isWithin(start: startMD,end: endMD) {
                                return MATCH_FAILURE
                            }
                        } else {
                            // No crossing month boundary
                            if !(dateSpecificationDay! <=  componentsDay && componentsDay <= dateSpecificationThroughDay!) {
                                return MATCH_FAILURE
                            }
                        }
                    }
                }
            }
        }
        
        let supportsWeekday: Bool = calendar.supports(calendarComponent: .weekday)
        if supportsWeekday {
            if !(components.weekday?.matches(weekdays: dateSpecification.weekdays) ?? false) {
                return MATCH_FAILURE
            }
        }
        
        if dateSpecification.recurrence != nil && dateSpecification.weekdays != nil {
            let daysInMonth = calendar.daysInMonth(for: date, locationData: components.locationData) ?? 1

            if calendar is ASACalendarWithWeeks {
                let calendarSupportingWeeks = calendar as! ASACalendarWithWeeks
                let daysPerWeek = calendarSupportingWeeks.daysPerWeek
                
                if !(components.day!.matches(recurrence: dateSpecification.recurrence!, lengthOfWeek: daysPerWeek, lengthOfMonth: daysInMonth)) {
                    return MATCH_FAILURE
                }
            }
        }
        
        if miscellaneous.isEaster {
            let matchesAndStartAndEndDates = matchEasterEvent(date: date, calendar: calendar, startDateSpecification: dateSpecification, components: components, startOfDay: startOfDay, startOfNextDay: startOfNextDay, dateMJD: dateMJD)
            if !matchesAndStartAndEndDates.matches {
                return MATCH_FAILURE
            }
        } else if miscellaneous.isEquinoxOrSolstice {
            let matchesAndStartAndEndDates = matchEquinoxOrSolstice(type: miscellaneous!, startOfDay: startOfDay, startOfNextDay: startOfNextDay, offsetDays: dateSpecification.offsetDays ?? 0)
            if !matchesAndStartAndEndDates.matches {
                return MATCH_FAILURE
            } else {
                start = matchesAndStartAndEndDates.startDate!
                end = matchesAndStartAndEndDates.endDate!
            }
        } else if miscellaneous.isTimeChange {
            let matchesAndStartAndEndDates = matchTimeChange(timeZone: locationData.timeZone, startOfDay: startOfDay, startOfNextDay: startOfNextDay)
            if !matchesAndStartAndEndDates.matches {
                return MATCH_FAILURE
            } else {
                start = matchesAndStartAndEndDates.startDate!
                end = matchesAndStartAndEndDates.endDate!
            }
        }
        
        if miscellaneous.isMoonPhase {
            let matchesAndStartAndEndDates = matchMoonPhase(startOfDay: startOfDay, startOfNextDay: startOfNextDay, dateSpecification: dateSpecification, components: components)
            if !matchesAndStartAndEndDates.matches {
                return MATCH_FAILURE
            } else {
                start = matchesAndStartAndEndDates.startDate!
                end = matchesAndStartAndEndDates.endDate!
            }
        }
        
        return ASAMatchResult(matches: true, startDate: start, endDate: end, cycle: nil, dayInCycle: nil)
    } // func matchOneDayOrLess(date:  Date, calendar:  ASACalendar, locationData:  ASALocation, dateSpecification:  ASADateSpecification, components: ASADateComponents, startOfDay: Date, startOfNextDay: Date) -> ASAMatchResult
    
    fileprivate func solarStartAndEndDates(eventSpecification: ASAEventSpecification, appropriateCalendar: ASACalendar, date: Date, locationData: ASALocation, previousSunset: Date, nightHourLength: TimeInterval, sunrise: Date, hourLength: TimeInterval, previousOtherDusk: Date, otherNightHourLength: TimeInterval, otherDawn: Date, otherHourLength: TimeInterval, startOfDay: Date, startOfNextDay: Date, type: ASAEventSpecificationType) -> (startDate: Date?, endDate: Date?) {
        let location = locationData.location
        let timeZone = locationData.timeZone
        
        var startDate: Date?
        var endDate: Date?
        
        if eventSpecification.isAllDay {
            startDate = appropriateCalendar.startOfDay(for: date, locationData: locationData)
            endDate   = appropriateCalendar.startOfNextDay(date: date, locationData: locationData)
        } else {
            startDate = eventSpecification.startDateSpecification.date(date: date, location: location, timeZone: timeZone, previousSunset: previousSunset, nightHourLength: nightHourLength, sunrise: sunrise, hourLength: hourLength, previousOtherDusk: previousOtherDusk, otherNightHourLength: otherNightHourLength, otherDawn: otherDawn, otherHourLength: otherHourLength, startOfDay: startOfDay, startOfNextDay: startOfNextDay, type: type)
            if eventSpecification.endDateSpecification == nil {
                endDate = startDate
            } else {
                endDate = eventSpecification.endDateSpecification!.date(date: date, location: location, timeZone: timeZone, previousSunset: previousSunset, nightHourLength: nightHourLength, sunrise: sunrise, hourLength: hourLength, previousOtherDusk: previousOtherDusk, otherNightHourLength: otherNightHourLength, otherDawn: otherDawn, otherHourLength: otherHourLength, startOfDay: startOfDay, startOfNextDay: startOfNextDay, type: type)
            }
        }
        return (startDate, endDate)
    }
    
    func fileEmoji() -> String? {
        return self.eventsFile?.symbol
    } // func fileEmoji() -> String?
    
    fileprivate func processEventSpecification(calendar: ASACalendar, eventSpecification: ASAEventSpecification, otherCalendars: [ASACalendarCode : ASACalendar], components: ASADateComponents, date: Date, locationData: ASALocation, startOfDay: Date, startOfNextDay: Date, previousSunset: Date, nightHourLength: TimeInterval, sunrise: Date, hourLength: TimeInterval, previousOtherDusk: Date, otherNightHourLength: TimeInterval, otherDawn: Date, otherHourLength: TimeInterval, regionCode: String?, location: CLLocation, timeZone: TimeZone, requestedLocaleIdentifier: String, eventCalendarName: String, calendarTitle: String, clock: ASAClock, eventsFileTemplates: Dictionary<String, ASAEventSpecification>?) -> ASAEvent? {
        let matchesRegionCode: Bool = eventSpecification.match(regionCode: regionCode, latitude: location.coordinate.latitude)
        if !matchesRegionCode {
            return nil
        }
        
        var appropriateCalendar:  ASACalendar = calendar
        if eventSpecification.calendarCode != nil {
            let probableAppropriateCalendar = otherCalendars[eventSpecification.calendarCode!]
            if probableAppropriateCalendar != nil {
                appropriateCalendar = probableAppropriateCalendar!
            }
        }
        var appropriateComponents: ASADateComponents
        if calendar.calendarCode == appropriateCalendar.calendarCode {
            appropriateComponents = components
        } else {
            appropriateComponents = appropriateCalendar.dateComponents([.era, .year, .month, .day, .weekday], from: date, locationData: locationData)
        }
                
        let temp = self.match(date: date, calendar: appropriateCalendar, locationData: locationData, eventSpecification: eventSpecification, components: appropriateComponents, startOfDay: startOfDay, startOfNextDay: startOfNextDay, previousSunset: previousSunset, nightHourLength: nightHourLength, sunrise: sunrise, hourLength: hourLength, previousOtherDusk: previousOtherDusk, otherNightHourLength: otherNightHourLength, otherDawn: otherDawn, otherHourLength: otherHourLength, type: eventSpecification.type)
        let matchesDateSpecifications = temp.matches
        let returnedStartDate         = temp.startDate
        let returnedEndDate           = temp.endDate
        if !matchesDateSpecifications {
            return nil
        }
        
        let filledInEventSpecification = eventSpecification.filledIn(eventsFileTemplates: eventsFileTemplates)
        
        let eventsFileDefaultLocale = eventsFile!.defaultLocale

        var title: String
        if eventSpecification.type == .point && eventSpecification.startDateSpecification.miscellaneous.isTimeChange {
            let oneSecondBeforeChange = returnedStartDate!.addingTimeInterval(-1.0)
            let oneSecondAfterChange = returnedStartDate!.addingTimeInterval(1.0)
            let offsetBeforeChange = timeZone.daylightSavingTimeOffset(for: oneSecondBeforeChange)
            let offsetAfterChange = timeZone.daylightSavingTimeOffset(for: oneSecondAfterChange)
            if offsetBeforeChange < offsetAfterChange {
                title = NSLocalizedString("Spring ahead", comment: "")
            } else {
                title = NSLocalizedString("Fall back", comment: "")
            }
        } else {
            let NO_TITLE = ""
            title = filledInEventSpecification.eventTitle(requestedLocaleIdentifier: requestedLocaleIdentifier, eventsFileDefaultLocaleIdentifier: eventsFileDefaultLocale) ?? NO_TITLE
            
            if eventSpecification.type == .cycle {
                let rangeFirstNumber = eventSpecification.cycleRangeFirstNumber ?? 1
                let dayInCycle = temp.dayInCycle!
//                let cycleNumber = temp.cycle
                let range = eventSpecification.cycleRanges?.first(where: {                    $0.start <= dayInCycle && dayInCycle <= $0.end})
                let dayInRange = dayInCycle - range!.start + rangeFirstNumber
                let dayInRangeString = {
                    let cycleRangeNumberFormat = calendar.cycleNumberFormat(locale: Locale(identifier: requestedLocaleIdentifier))
                    if cycleRangeNumberFormat == .hebrew {
                        return dayInRange.hebrewNumeral
                    }
                    
                    return "\(dayInRange)"
                }()
                let subtitle = range?.subtitles.value(requestedLocaleIdentifier: requestedLocaleIdentifier, eventsFileDefaultLocaleIdentifier: eventsFileDefaultLocale) ?? NO_TITLE
                title = title.replacingOccurrences(of: "{{subtitle}}", with: subtitle).replacingOccurrences(of: "{{subindex}}", with: dayInRangeString)
            }
        }
        let color = self.color
        let locationString: String? = eventSpecification.eventLocation(requestedLocaleIdentifier: requestedLocaleIdentifier, eventsFileDefaultLocaleIdentifier: eventsFileDefaultLocale)
        let url: URL? = {
            var result = filledInEventSpecification.eventURL(requestedLocaleIdentifier: requestedLocaleIdentifier, eventsFileDefaultLocaleIdentifier: eventsFileDefaultLocale)
            if result == nil {
                result = eventsFile?.urls?[requestedLocaleIdentifier]
            }
            if result == nil {
                result = eventsFile?.urls?[eventsFileDefaultLocale]
            }
            return result
        }()
        
        let notes: String? = filledInEventSpecification.eventNotes(requestedLocaleIdentifier: requestedLocaleIdentifier, eventsFileDefaultLocaleIdentifier: eventsFileDefaultLocale)
        
        let emoji = filledInEventSpecification.emoji
        
        var newEvent = ASAEvent(title:  title, location: locationString, startDate: returnedStartDate, endDate: returnedEndDate, isAllDay: eventSpecification.isAllDay, timeZone: timeZone, url: url, notes: notes, color: color, calendarTitleWithLocation: eventCalendarName, calendarTitle: calendarTitle, calendarCode: appropriateCalendar.calendarCode, locationData:  locationData, recurrenceRules: eventSpecification.recurrenceRules, regionCodes: eventSpecification.regionCodes, excludeRegionCodes: eventSpecification.excludeRegionCodes, emoji: emoji, fileEmoji: fileEmoji(), type: eventSpecification.type)
        
        let eventIsTodayOnly = newEvent.isOnlyForRange(rangeStart: startOfDay, rangeEnd: startOfNextDay)
        let (startDateString, endDateString) = clock.startAndEndDateStrings(event: newEvent, eventIsTodayOnly: eventIsTodayOnly, location: locationData)

        newEvent.startDateString = startDateString
        newEvent.endDateString = endDateString
        
        if clock.eventsShouldShowSecondaryDates {
            let (secondaryStartDateString, secondaryEndDateString) =  ASAEventCalendar.secondaryClock.startAndEndDateStrings(event: newEvent, eventIsTodayOnly: eventIsTodayOnly, location: locationData)
            newEvent.secondaryStartDateString = secondaryStartDateString
            newEvent.secondaryEndDateString = secondaryEndDateString
        }

        return newEvent
    }
    
    func events(date:  Date, locationData:  ASALocation, eventCalendarName: String, calendarTitle:  String, calendar:  ASACalendar, otherCalendars: Dictionary<ASACalendarCode, ASACalendar>, regionCode:  String?, requestedLocaleIdentifier:  String, startOfDay:  Date, startOfNextDay:  Date, clock: ASAClock) -> (dateEvents: Array<ASAEvent>, timeEvents: Array<ASAEvent>) {
        let location = locationData.location
        let timeZone = locationData.timeZone
        
        var previousSunset                     = date
        var nightHourLength: TimeInterval      = 0
        var sunrise                            = date
        var hourLength: TimeInterval           = 0
        var previousOtherDusk                  = date
        var otherNightHourLength: TimeInterval = 0
        var otherDawn                          = date
        var otherHourLength: TimeInterval      = 0
        
        if calendar.calendarCode.isSunsetTransitionCalendar {
            let previousDate = date.oneDayBefore
            let previousEvents = previousDate.solarEvents(location: location, events: [.sunset, .dusk72Minutes], timeZone:  timeZone)
            let previousSunsetOptional = previousEvents[.sunset]
            if previousSunsetOptional == nil {
                return ([], [])
            }
            previousSunset = previousSunsetOptional! // שקיעה
            previousOtherDusk = previousEvents[.dusk72Minutes]!
            
            let solarEvents = date.solarEvents(location: location, events: [.sunrise, .sunset, .dawn72Minutes, .dusk72Minutes], timeZone:  timeZone)
            
            // According to the גר״א
            sunrise = solarEvents[.sunrise]! // נץ
            let sunset:  Date = solarEvents[.sunset]! // שקיעה
            
            let HOURS_PER_DAY_HALF = 12.0
            
            let nightLength = sunrise.timeIntervalSince(previousSunset)
            nightHourLength = nightLength / HOURS_PER_DAY_HALF
            
            let dayLength = sunset.timeIntervalSince(sunrise)
            hourLength = dayLength / HOURS_PER_DAY_HALF
            
            // According to the מגן אברהם
            otherDawn = solarEvents[.dawn72Minutes]! // עלות השחר
            let otherDusk = solarEvents[.dusk72Minutes]! // צאת הכוכבים
            
            let otherNightLength = otherDawn.timeIntervalSince(previousOtherDusk)
            otherNightHourLength = otherNightLength / HOURS_PER_DAY_HALF
            
            let otherDayLength = otherDusk.timeIntervalSince(otherDawn)
            otherHourLength = otherDayLength / HOURS_PER_DAY_HALF
        }
        
        var dateEvents:  Array<ASAEvent> = []
        var timeEvents:  Array<ASAEvent> = []
        
        let components = calendar.dateComponents([.era, .year, .month, .day, .weekday, .hour, .minute, .second, .nanosecond], from: date, locationData: locationData)
        
        for eventSpecification in self.eventsFile!.eventSpecifications {
            assert(previousSunset.oneDayAfter > date)
            
//            assert(startOfDay <= date)
//            assert(date < startOfNextDay)
            // TODO:  Assertion failure here!
            let newEvent = processEventSpecification(calendar: calendar, eventSpecification: eventSpecification, otherCalendars: otherCalendars, components: components, date: date, locationData: locationData, startOfDay: startOfDay, startOfNextDay: startOfNextDay, previousSunset: previousSunset, nightHourLength: nightHourLength, sunrise: sunrise, hourLength: hourLength, previousOtherDusk: previousOtherDusk, otherNightHourLength: otherNightHourLength, otherDawn: otherDawn, otherHourLength: otherHourLength, regionCode: regionCode, location: location, timeZone: timeZone, requestedLocaleIdentifier: requestedLocaleIdentifier, eventCalendarName: eventCalendarName, calendarTitle: calendarTitle, clock: clock, eventsFileTemplates: eventsFile!.templateSpecifications)
            
            if newEvent != nil {
                if (eventSpecification.titles != nil || eventSpecification.inherits != nil) {
                    if newEvent!.isAllDay {
                        dateEvents.append(newEvent!)
                    } else {
                        timeEvents.append(newEvent!)
                    }
                }
                
                let nonoverlappingSubEvents: [ASAEventSpecification]? = eventSpecification.nonoverlappingSubEvents
                if nonoverlappingSubEvents != nil {
                    for subEventSpecification in nonoverlappingSubEvents! {
                        let newEvent = processEventSpecification(calendar: calendar, eventSpecification: subEventSpecification, otherCalendars: otherCalendars, components: components, date: date, locationData: locationData, startOfDay: startOfDay, startOfNextDay: startOfNextDay, previousSunset: previousSunset, nightHourLength: nightHourLength, sunrise: sunrise, hourLength: hourLength, previousOtherDusk: previousOtherDusk, otherNightHourLength: otherNightHourLength, otherDawn: otherDawn, otherHourLength: otherHourLength, regionCode: regionCode, location: location, timeZone: timeZone, requestedLocaleIdentifier: requestedLocaleIdentifier, eventCalendarName: eventCalendarName, calendarTitle: calendarTitle, clock: clock, eventsFileTemplates: eventsFile!.templateSpecifications)

                        if newEvent != nil {
                            if newEvent!.isAllDay {
                                dateEvents.append(newEvent!)
                            } else {
                                timeEvents.append(newEvent!)
                            }

                            break
                        }
                    } // for subEventSpecification in nonoverlappingSubEvents!
                }
                
                let overlappingSubEvents: [ASAEventSpecification]? = eventSpecification.overlappingSubEvents
                if overlappingSubEvents != nil {
                    for subEventSpecification in overlappingSubEvents! {
                        let newEvent = processEventSpecification(calendar: calendar, eventSpecification: subEventSpecification, otherCalendars: otherCalendars, components: components, date: date, locationData: locationData, startOfDay: startOfDay, startOfNextDay: startOfNextDay, previousSunset: previousSunset, nightHourLength: nightHourLength, sunrise: sunrise, hourLength: hourLength, previousOtherDusk: previousOtherDusk, otherNightHourLength: otherNightHourLength, otherDawn: otherDawn, otherHourLength: otherHourLength, regionCode: regionCode, location: location, timeZone: timeZone, requestedLocaleIdentifier: requestedLocaleIdentifier, eventCalendarName: eventCalendarName, calendarTitle: calendarTitle, clock: clock, eventsFileTemplates: eventsFile!.templateSpecifications)

                        if newEvent != nil {
                            if newEvent!.isAllDay {
                                dateEvents.append(newEvent!)
                            } else {
                                timeEvents.append(newEvent!)
                            }
                        }
                    } // for subEventSpecification in overlappingSubEvents!
                }
            }
        } // for eventSpecification in self.eventsFile.eventSpecifications
        return (dateEvents, timeEvents)
    } // func events(date:  Date, locationData:  ASALocation, eventCalendarName: String, calendarTitle:  String, calendar:  ASACalendar, otherCalendars: Dictionary<ASACalendarCode, ASACalendar>, regionCode:  String?, requestedLocaleIdentifier:  String, startOfDay:  Date, startOfNextDay:  Date) -> (dateEvents: Array<ASAEvent>, timeEvents: Array<ASAEvent>)
    
    func eventCalendarNameWithPlaceName(locationData:  ASALocation, localeIdentifier:  String) -> String {
        let localizableTitle = self.eventCalendarNameWithoutPlaceName(localeIdentifier: localeIdentifier)
        let oneLineAddress = locationData.shortFormattedOneLineAddress
        return "\(NSLocalizedString(localizableTitle, comment: "")) • \(oneLineAddress)"
    } // func eventCalendarName(locationData:  ASALocation) -> String
    
    func autolocalizableRegionCode() -> String? {
        return self.eventsFile!.autolocalizableRegionCode()
    }
    
    func eventCalendarNameWithoutPlaceName(localeIdentifier:  String) -> String {
        if self.eventsFile == nil {
            return self.fileName
        }
        
        return self.eventsFile!.eventCalendarNameWithoutPlaceName(localeIdentifier: localeIdentifier)
    } // func eventCalendarNameWithoutPlaceName(localeIdentifier:  String) -> String
    
    static let secondaryClock = ASAClock.generic
} // class ASAEventCalendar


// MARK: -

struct ASABuiltInEventCalendarFileRecord {
    let fileName: String
    let error: Error?
    let emoji: String?
    let eventCalendarNameWithoutPlaceName: String
    let numberOfEventSpecifications: Int
    let color: SwiftUI.Color
}

class ASABuiltInEventCalendarFileData {
    var records: Array<ASABuiltInEventCalendarFileRecord> = []
}

extension ASAEventCalendar {
    fileprivate static let builtInEventCalendarFileNamesCache = NSCache<NSString, ASABuiltInEventCalendarFileData>()

    class func builtInEventCalendarFileRecords(calendarCode:  ASACalendarCode) -> ASABuiltInEventCalendarFileData {
        let temp = ASAEventCalendar.builtInEventCalendarFileNamesCache.object(forKey: NSString(string: calendarCode.rawValue))
        if temp != nil {
            return temp!
        }
        
        let mainBundle = Bundle.main
        let URLs = mainBundle.urls(forResourcesWithExtension: "json", subdirectory: nil)
        let rawFileNames: Array<String> = URLs!.map {
            $0.deletingPathExtension().lastPathComponent
        }
        
        var unsortedRecords: Array<ASABuiltInEventCalendarFileRecord> = []
        let localeIdentifier: String = Locale.current.identifier
        for fileName in rawFileNames {
            let (eventsFile, error) = ASAEventsFile.builtIn(fileName: fileName)
            if eventsFile != nil {
                if eventsFile!.calendarCode.matches(calendarCode) {
                    let numberOfEventSpecifications: Int = eventsFile!.numberOfEventSpecifications
                    unsortedRecords.append(ASABuiltInEventCalendarFileRecord(fileName: fileName, error: error, emoji: eventsFile!.symbol, eventCalendarNameWithoutPlaceName: eventsFile!.eventCalendarNameWithoutPlaceName(localeIdentifier: localeIdentifier), numberOfEventSpecifications: numberOfEventSpecifications, color: eventsFile!.calendarColor))
                }
            }
        } // for fileName
        let records = unsortedRecords.sorted(by: {$0.eventCalendarNameWithoutPlaceName < $1.eventCalendarNameWithoutPlaceName})
        let result = ASABuiltInEventCalendarFileData()
        result.records = records
        
        ASAEventCalendar.builtInEventCalendarFileNamesCache.setObject(result, forKey: NSString(string: calendarCode.rawValue))
        
        return result
    } // func builtInEventCalendarFileRecords(calendarCode:  ASACalendarCode) -> ASABuiltInEventCalendarFileData
} // extension ASAEventCalendar

extension Array where Element == ASAEvent {
    func containsDuplicate(of event: ASAEvent) -> Bool {
        let firstIndex = self.firstIndex(where: { $0.title == event.title && $0.location == event.location && $0.startDate == event.startDate && $0.calendarTitleWithLocation == event.calendarTitleWithLocation })
        // NOTE:  We do not check the end date, as the switch to daylight savings time can screw that up.
        return firstIndex != nil
    } // func containsDuplicate(of event: ASAEvent) -> Bool
} // extension Array where Element == ASAEventCompatible

