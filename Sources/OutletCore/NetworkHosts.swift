import Foundation

/// Host names and URL constants for PWR and the public store lookup.
/// Brand scan excludes only this file. Nothing else belongs here.
public enum NetworkHosts {
    public static let pwrHost = "pwr.dominos.com"
    public static let pwrOrigin = "https://pwr.dominos.com"
    public static let pwrRootURL = "https://pwr.dominos.com/"
    public static let pwrLoginURL = "https://pwr.dominos.com/PWR/Login.aspx"
    public static let pwrAppURL = "https://pwr.dominos.com/PWR/MobileJS/MobileKeys.aspx?RPT=747&RGID=1"
    public static let findAddressHost = "api.dominos.com"
    public static let findAddressURL = "https://api.dominos.com/store-locator-international-service/findAddress"
    public static let storeLocatorHost = "order.dominos.com"
    public static let storeLocatorURL = "https://order.dominos.com/power/store-locator"
    public static let storeProfileHost = "order.dominos.com"
    public static let storeProfilePrefix = "https://order.dominos.com/power/store/"
    public static let storeProfileSuffix = "/profile"
}
