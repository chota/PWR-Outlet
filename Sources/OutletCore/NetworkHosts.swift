import Foundation

/// Host names and URL constants for PWR and the public store lookup.
/// Brand scan excludes only this file. Nothing else belongs here.
public enum NetworkHosts {
    public static let pwrHost = "pwr.dominos.com"
    public static let pwrOrigin = "https://pwr.dominos.com"
    public static let pwrRootURL = "https://pwr.dominos.com/"
    public static let pwrLoginURL = "https://pwr.dominos.com/PWR/Login.aspx"
    public static let pwrDefaultURL = "https://pwr.dominos.com/PWR/default.aspx"
    public static let pwrAppURL = "https://pwr.dominos.com/PWR/MobileJS/MobileKeys.aspx?RPT=747&RGID=1&RsgID=1"
    public static let pwrReportJSONURL = "https://pwr.dominos.com/PWR/MobileJS/MobileJSWebService.asmx/GetReportJSON"
    public static let pwrScopeOptionsURL = "https://pwr.dominos.com/PWR/MobileJS/MobileJSWebService.asmx/GetScopeOptionsJSON"
    public static let pwrStoreSelectorURL = "https://pwr.dominos.com/PWR/MobileJS/MobileJSWebService.asmx/GetPwrSpaPopupSelectionDataJSON?scopeCode=%22sr_selectmany%22"
    public static let pwrLogoutUserURL = "https://pwr.dominos.com/PWR/MobileJS/MobileJSWebService.asmx/LogoutUser"
    public static let pwrLogoutPageURL = "https://pwr.dominos.com/PWR/Logout.aspx"
    public static let pwrKeysPost747URL = "https://pwr.dominos.com/PWR/MobileJS/MobileKeys.aspx?RPT=747&RGID=1&RsgID=1"
    public static let pwrKeysPost4URL = "https://pwr.dominos.com/PWR/MobileJS/MobileKeys.aspx?RPT=4&RGID=2"
    public static let pwrKeysPost710URL = "https://pwr.dominos.com/PWR/MobileJS/MobileKeys.aspx?RPT=710&RGID=2"
    public static let pwrOrderDetailPostURL = "https://pwr.dominos.com/PWR/KeysOrderDetail.aspx?RGID=2"
    public static let pwrLaborClockPostURL = "https://pwr.dominos.com/PWR/MobileJS/MobileKeys.aspx?RPT=75080&RGID=2"
    public static let pwrDailyLaborVariancePostURL = "https://pwr.dominos.com/PWR/KeysDailyLaborVariance.aspx?RGID=2"
    public static let pwrLaborViewerPostURL = "https://pwr.dominos.com/PWR/DXXRDV.axd"
    public static let pwrLaborVariancePostURL = "https://pwr.dominos.com/PWR/KeysLaborVariance.aspx?RGID=2"
    public static let findAddressHost = "api.dominos.com"
    public static let findAddressURL = "https://api.dominos.com/store-locator-international-service/findAddress"
    public static let storeLocatorHost = "order.dominos.com"
    public static let storeLocatorURL = "https://order.dominos.com/power/store-locator"
    public static let storeProfileHost = "order.dominos.com"
    public static let storeProfilePrefix = "https://order.dominos.com/power/store/"
    public static let storeProfileSuffix = "/profile"
    public static let storeLocatorOrigin = "https://www.dominos.com/"
    public static let storeProfileOrigin = "https://order.dominos.com/"
}
