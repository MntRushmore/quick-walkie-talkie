import ClockKit
import Foundation

final class ComplicationController: NSObject, CLKComplicationDataSource {
    func getComplicationDescriptors(handler: @escaping ([CLKComplicationDescriptor]) -> Void) {
        handler([
            CLKComplicationDescriptor(
                identifier: "qwt.walkie",
                displayName: "Quick Walkie Talkie",
                supportedFamilies: CLKComplicationFamily.allCases
            ),
        ])
    }

    func getCurrentTimelineEntry(
        for complication: CLKComplication,
        withHandler handler: @escaping (CLKComplicationTimelineEntry?) -> Void
    ) {
        handler(entry(for: complication))
    }

    func getTimelineEndDate(for complication: CLKComplication, withHandler handler: @escaping (Date?) -> Void) {
        handler(nil)
    }

    func getPrivacyBehavior(for complication: CLKComplication, withHandler handler: @escaping (CLKComplicationPrivacyBehavior) -> Void) {
        handler(.showOnLockScreen)
    }

    private func entry(for complication: CLKComplication) -> CLKComplicationTimelineEntry {
        let unread = UserDefaults.standard.integer(forKey: "qwt.unreadTotal")
        let name = UserDefaults.standard.string(forKey: "qwt.favoriteName") ?? "Walkie"
        let short = unread > 0 ? "\(unread)" : "WT"
        let detail = unread > 0 ? "\(unread) missed" : "Hold to talk"
        let template: CLKComplicationTemplate
        switch complication.family {
        case .modularSmall:
            template = CLKComplicationTemplateModularSmallSimpleText(textProvider: CLKSimpleTextProvider(text: short))
        case .circularSmall:
            template = CLKComplicationTemplateCircularSmallSimpleText(textProvider: CLKSimpleTextProvider(text: short))
        case .utilitarianSmall, .utilitarianSmallFlat:
            template = CLKComplicationTemplateUtilitarianSmallFlat(textProvider: CLKSimpleTextProvider(text: short))
        case .utilitarianLarge:
            template = CLKComplicationTemplateUtilitarianLargeFlat(textProvider: CLKSimpleTextProvider(text: "\(name) · \(detail)"))
        case .graphicCorner:
            template = CLKComplicationTemplateGraphicCornerStackText(
                innerTextProvider: CLKSimpleTextProvider(text: short),
                outerTextProvider: CLKSimpleTextProvider(text: "Walkie")
            )
        case .graphicCircular:
            template = CLKComplicationTemplateGraphicCircularStackText(
                line1TextProvider: CLKSimpleTextProvider(text: "WT"),
                line2TextProvider: CLKSimpleTextProvider(text: short)
            )
        default:
            template = CLKComplicationTemplateModularLargeStandardBody(
                headerTextProvider: CLKSimpleTextProvider(text: "Walkie"),
                body1TextProvider: CLKSimpleTextProvider(text: name),
                body2TextProvider: CLKSimpleTextProvider(text: detail)
            )
        }
        return CLKComplicationTimelineEntry(date: Date(), complicationTemplate: template)
    }
}
