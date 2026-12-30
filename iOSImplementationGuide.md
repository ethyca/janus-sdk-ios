# Janus SDK 
## iOS Implementation Guide

### Requirements

- iOS 15 or later
- Xcode 26.0 or later. We build each release with Xcode 26.0.1, the oldest Xcode 26 available to our build machines, and it uses the same Swift 6.2 compiler as Xcode 26.0, so any Xcode from 26.0 on can read it.

### Installation

#### Swift Package Manager

Open Xcode > File > Add Packages… and add "https://github.com/ethyca/janus-sdk-ios.git", or modify `Package.swift` as follows:

```swift
dependencies: [
    .package(url: "https://github.com/ethyca/janus-sdk-ios.git", from: "1.7.0")
]
```

#### CocoaPods

JanusSDK isn't published to the CocoaPods trunk, so point CocoaPods at its podspec directly. No `source` line is needed:

```ruby
target 'YourApp' do
  pod 'JanusSDK', :podspec => 'https://raw.githubusercontent.com/ethyca/janus-sdk-ios/1.7.0/JanusSDK.podspec'
end
```

To upgrade, change the version in the URL.

### Custom Logging

The Janus SDK supports custom logging implementations through the `JanusLogger` protocol. This is useful for debugging, monitoring, and integrating with your app's existing logging infrastructure.

#### JanusLogger Protocol

```swift
public protocol JanusLogger {
    func log(_ message: String, level: LogLevel, metadata: [String: String]?, error: Error?)
}

public enum LogLevel {
    case verbose, debug, info, warning, error
}
```

For example:

```swift
struct MyCustomJanusLogger: JanusLogger {
    func log(_ message: String, level: LogLevel, metadata: [String: String]?, error: Error?) {
        print("[Janus \(level)] \(message)")
    }
}
```

#### Setting a Custom Logger

If you have implemented your own custom logger implementation, be sure to call setLogger() prior to initialize() in order to receive logs that occur during the initialization of the SDK.

```swift
// Set custom logger BEFORE initializing Janus
let myCustomLogger = MyCustomJanusLogger()
Janus.setLogger(myCustomLogger)

// Now initialize Janus - logs during initialization will use your custom logger
let config = JanusConfiguration(
    apiHost: "https://privacy-plus.yourhost.com",
    propertyId: "FDS-A0B1C2"
)

Janus.initialize(config: config) { success, error in
    // Handle initialization result
}
```

### Initialization

📌 Initialize the SDK in `AppDelegate` or `SceneDelegate`

Before using Janus, initialize it inside `application(_:didFinishLaunchingWithOptions:)`. Janus must be fully initialized before any of its functions are available for use. All code that interacts with Janus should wait for the callback from `initialize()` to execute.

The `initialize()` completion can run on a background queue. Switch to the main queue (`DispatchQueue.main.async`) before you touch UIKit from it, for example to call `showExperience(from:)` or update a view.

A SwiftUI app has no `AppDelegate` by default. Add one with `@UIApplicationDelegateAdaptor` and initialize Janus in its `application(_:didFinishLaunchingWithOptions:)`:

```swift
import SwiftUI
import JanusSDK

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let config = JanusConfiguration(apiHost: "https://privacy.example.com")
        Janus.initialize(config: config) { success, error in
            // Handle the result. Switch to the main queue before touching UI
        }
        return true
    }
}

@main
struct YourApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
```

In addition, most of the errors from initialization will come back on this callback as an error event (see `JanusError` in the main documentation). Errors should be handled gracefully (i.e., if the region could not be determined, presenting a region selector to the user) and `initialize()` should be called again with new configuration data.

### Error Handling

The SDK provides specific error types through the `JanusError` enum that help you understand what went wrong during initialization. Handling these errors appropriately is crucial for a good user experience. For example:

- If `noRegionProvided` occurs, show a region selector to the user and reinitialize
- For `networkError`, provide a retry option
- With `invalidConfiguration`, check your configuration values for correctness

`error.localizedDescription` describes the case (for example `Authentication failed with the API`, which means the privacy-experience endpoint returned 401/403 — usually `apiHost` pointing at an authenticated API host rather than the Privacy Center), and `(error as? JanusError)?.caseName` gives the case as a stable string for logging.

Here's a complete example of initialization with proper error handling:

```swift
import JanusSDK

Janus.initialize(config: config) { success, error in
    if success {
        // ✅ Initialization complete, Janus is now ready to use
    } else if let janusError = error as? JanusError {
        // Handle specific error types
        switch janusError {
        case .noRegionProvided:
            // Show region selector to user, then reinitialize with selected region
            presentRegionSelector { selectedRegion in
                let newConfig = JanusConfiguration(
                    apiHost: config.apiHost,
                    privacyCenterHost: config.privacyCenterHost,
                    propertyId: config.propertyId,
                    ipLocation: false,
                    region: selectedRegion,
                    consentFlagType: config.consentFlagType,
                    consentNonApplicableFlagMode: config.consentNonApplicableFlagMode
                )
                Janus.initialize(config: newConfig) { /* handle result */ }
            }
        case .networkError(let error):
            // Show network error and retry option
            presentNetworkError(error: error) {
                Janus.initialize(config: config) { /* handle result */ }
            }
        case .invalidConfiguration:
            // Log the error and check configuration values
            debugPrint("Invalid configuration provided: \(config)")
        case .apiError(let message):
            // Handle API-specific errors
            debugPrint("API error occurred: \(message)")
        case .invalidRegion:
            // Handle invalid region code
            debugPrint("Invalid region code provided: \(config.region ?? "nil")")
        case .invalidExperience:
            // Handle missing or invalid experience data
            debugPrint("Invalid or missing privacy experience data")
        default:
            // Generic error handling
            debugPrint("An unexpected error occurred: \(janusError.localizedDescription)")
        }
    }
}
```

> Note: The `presentRegionSelector` and `presentNetworkError` functions in the example above are placeholders for your app's UI components and are not part of the JanusSDK.

📌 Sample Configuration

```swift
// Configure Janus with required credentials and settings
let config = JanusConfiguration(
    apiHost: "https://privacy-plus.yourhost.com",             // 🌎 Consent API base URL: your Privacy Center URL (REQUIRED)
    privacyCenterHost: "https://privacy-center.yourhost.com", // 🏢 Privacy Center URL for the TCF experience (default: apiHost)
    propertyId: "FDS-A0B1C2",                                 // 🏢 Property identifier for this app
    ipLocation: true,                                         // 📍 Use IP-based geolocation (default true)
    region: "US-CA",                                          // 🌎 Provide if geolocation is false or fails
    fidesEvents: true,                                        // 🔄 Map JanusEvents to FidesJS events in WebViews (default true)
    autoShowExperience: true,                                 // 🚀 Automatically show privacy experience after initialization (default true)
    saveUserPreferencesToFides: true,                         // 💾 Save user preferences to Fides via privacy-preferences API (default true)
    saveNoticesServedToFides: true,                           // 💾 Save notices served to Fides via notices-served API (default true)
    consentFlagType: .boolean,                                // 🎯 Format for consent values (default boolean)
    consentNonApplicableFlagMode: .omit,                      // 🔄 Handle non-applicable notices (default omit)
    enableATT: true,                                          // 📲 Request Apple ATT permission before showing the privacy experience (default false, iOS 14+)
    enableAgeSignal: true,                                    // Request the user's age range from iOS during initialization (default false, iOS 26+)
    ageBracket: nil,                                          // An age bracket your app already knows; it wins over the iOS age range (default nil)
    enableBannerMode: true,                                   // 🪧 Show banner_and_modal experiences as a compact banner first (default false)
    disabledNotices: nil                                      // Keys of notices the user can't change in the Janus screens (default nil)
)
```

`apiHost` is the base URL of the consent API Janus calls: it fetches the experience, saves preferences and records notices served under its `/api/v1/` path. Use your Privacy Center URL, which serves that API without authentication; an API host that requires authentication makes initialization fail with a 401 or 403. `privacyCenterHost` is where Janus loads the TCF experience from, the Privacy Center's `/embedded-consent.html` page. When it's empty, Janus loads it from `apiHost` instead, so with `apiHost` set to your Privacy Center URL you can leave `privacyCenterHost` out. Set it when `apiHost` points at another host: a TCF host that doesn't serve the Privacy Center page makes the experience close with `load_failed`.

### Display Privacy Notice

📌 Subscribe to Consent Events

Before showing the privacy notice, listen for consent-related events.

```swift
let listenerId = Janus.addConsentEventListener { event in
    // ✅ Handle consent event by event.type
    // additional properties may be available on event.detail
}

// ✅ Remove the event listener when no longer needed
Janus.removeConsentEventListener(listenerId: listenerId)
```

`experienceClosed` carries `closeMethod`. A TCF experience that never becomes usable closes with `load_failed` (the page failed to load, or loaded without fides.js; the page comes from `privacyCenterHost`, or from `apiHost` when `privacyCenterHost` is empty, and that host must serve the Privacy Center) or `load_timeout` (nothing settled the load within 30 seconds), and the SDK logs the URL at error level.

📌 Show the Privacy Notice

```swift
// Example of conditionally showing a button based on hasExperience
// This might be in your SwiftUI view:
if Janus.hasExperience {
    Button("Show Privacy Experience") {
        // When the button is tapped, show the experience
        if let viewController = UIApplication.shared.windows.first?.rootViewController {
            Janus.showExperience(from: viewController)
        }
    }
}

// In UIKit you might do:
privacyButton.isHidden = !Janus.hasExperience

// The showExperience method already checks hasExperience internally,
// so you don't need to check it again before calling the method:
@IBAction func showPrivacyExperience(_ sender: UIButton) {
    Janus.showExperience(from: self) // 'self' should be your UIViewController
}
```

### Check Consent Status

```swift
// Get a single consent value
let analyticsConsent = Janus.consent["analytics"] ?? false

// Get all the user's consent choices
let consent = Janus.consent

// The IAB GPP keys Janus writes in a US notice experience with GPP enabled
let gppValues = Janus.iabGPPValues

// Fides string in format TC_STRING,AC_STRING,GPP_STRING,NC_STRING
// TC_STRING: IAB TCF string, AC_STRING: Google Additional Consent, 
// GPP_STRING: IAB GPP string, NC_STRING: Base64 Notice Consent preferences
let fides_string = Janus.fides_string
```

In a US notice experience with GPP enabled, the GPP part of `fides_string` and the `IABGPP_*` keys are written just after the choices are stored: usually within a few milliseconds, and up to about a second for the first encode after launch. See [Global Privacy Platform (GPP)](#global-privacy-platform-gpp).

### Programmatic Consent Updates

Use `setConsent()` to write consent values directly to the SDK from native code — without showing the privacy experience UI. This is intended for two scenarios:

1. **Bidirectional WebView sync** — your app hosts a FidesJS page in a custom `WKWebView` and needs to push web-originated consent into native storage via a JS bridge.
2. **Legacy consent migration** — users already consented through an older flow; carry their choice into the SDK so they aren't re-prompted. They aren't prompted again only when `values` holds a value for every notice in the experience, notice-only ones included: while any notice has no stored value, `shouldShowExperience` stays true and the experience shows once more, with the carried-over choices preselected. Call `setConsent()` after `initialize` completes and before the experience shows, with `autoShowExperience` turned off. `setConsent()` only saves to Fides when an experience is loaded, so a call made before then stores consent on the device and never sends it to Fides. Pass the external provider consent method so Fides records the consent as carried over.

```swift
// Minimal call — local persist only, no server sync
Janus.setConsent(values: ["analytics": true, "marketing": false])

// With a fides string (e.g. from a FidesJS FidesUpdated event)
Janus.setConsent(
    values: ["analytics": true],
    fidesString: "CPz4OMAP...",
    consentMethod: .fidesJsUpdate
)

// With server sync — requires an experience to be loaded
// Silently no-ops the network call if no experience is available
Janus.setConsent(
    values: ["analytics": true],
    consentMethod: .save,
    saveToFides: true
)

// Migrating consent recorded before Janus. Call after initialize completes: the Fides save needs a loaded experience
// The method lets Fides tell it apart from a choice made in the experience
Janus.setConsent(
    values: ["data_sales_and_sharing": false],
    consentMethod: .externalProvider,
    saveToFides: true
)
```

A `JanusEvent` (`.EXPERIENCE_SELECTION_UPDATED`) is fired to all registered listeners after consent is written, identical to the event fired when a user submits the privacy experience UI.

`setConsent()` returns once the choices are stored. In a US notice experience with GPP enabled, the `IABGPP_*` keys follow shortly after, announced by `.GPP_KEYS_UPDATED`: when `setConsent()` returns they are absent (Janus removes them when the choices change), or already the new ones if the write finished first. Read them on `.GPP_KEYS_UPDATED`. `setConsent()` never decodes a GPP string: to set the choices from one, use [`applyConsentString`](#apply-a-consent-string-from-another-source).

**With `enableATT` on and tracking denied or restricted,** `setConsent()` stores `false` for every non-exempt notice, even if you pass `true`, and saves that to Fides when `saveToFides` is set. Janus logs a warning naming the notices it switched off. ATT-exempt and notice-only notices keep the values you pass.

**With an `under13` age bracket,** `setConsent()` stores `false` for any GPC-flagged notice you try to switch on, unless you pass `consentMethod: .parentalConsent`. See [Minor Age Signal](#minor-age-signal).

`clearConsent()` resets all stored consent values and optionally clears metadata timestamps:

```swift
Janus.clearConsent()                     // clear values, keep timestamps
Janus.clearConsent(clearMetadata: true)  // clear everything
```

### External User ID

Use `setExternalId()` to attach your application's own user identifier (e.g. an Auth0 `sub` or database UUID) to every consent and notices-served request the SDK sends to Fides. Fides stores this on the `BrowserIdentity` of each request, letting it link consent records to a known user — which enables DSR (data subject request) correlation and consent merging across a user's devices.

Call it after the user logs in. Pass `nil` to clear the identifier on logout. The value is held in memory for the lifetime of the SDK and applied to all *subsequent* API calls; it does not retroactively update records already sent.

```swift
// After login — associate consent with your app's user ID
Janus.setExternalId("auth0|abc123")

// On logout — stop associating consent with the user
Janus.setExternalId(nil)
```

### Sync Consent on Login

With `consentSync` on, Janus keeps a signed-in person's notice choices the same across their devices and the web, the same way FidesJS does with `fides_consent_sync`. It is off by default, and with it off Janus behaves as before.

```swift
let config = JanusConfiguration(
    apiHost: "https://privacy.example.com",
    propertyId: "FDS-EXAMPLE",
    consentSync: true
)
```

When the person signs in, pass their ID and, if your backend has one, the `fides_string` it read for them from Fides' `current-privacy-preferences`:

```swift
Janus.setExternalId("user-123", fidesString: stringFromYourBackend)
```

The first call that links the device to that ID does two things. First, it sends the choices made on this device before sign-in, with the time they were made, so Fides keeps the newest choice for each notice. Second, it applies the choices in the string on this device only. Where the device and the string disagree, the opt-out wins, because the string carries no times. The age-signal gates and App Tracking Transparency still apply, so a string can opt a protected minor out but never in.

Later calls with the same ID ignore the string, so a string read before a recent save can't undo it. Call `setExternalId` again on each launch, because the ID is held in memory. If no experience is loaded yet, for example because `initialize` hasn't finished, the link runs once one loads.

On sign-out, call `clearIdentity()`. It clears the stored consent and gives the device a new device ID, so the next person starts fresh. Signing in as a different person does the same before linking. Managed web views that are open start again too, with no consent and a new device ID. Janus also overwrites every `fides_consent` cookie in the shared web view cookie store with a fresh one, and a managed web view that loads with consent from before the sign-out is reset instead of taken in. With sync on, `setExternalId(nil)` also calls `clearIdentity()` when an ID is linked, and does nothing otherwise, so it is safe to call on every launch.

If your app shows FidesJS in web views of its own and seeds them with Janus's device ID, also give the page `Janus.linkedExternalId` as its `external_id`. It is nil when sync is off or nothing is linked.

```swift
Janus.clearIdentity()
```

You can call `setExternalId` and `clearIdentity` from any thread. With sync on, Janus does the work on the main thread, because it updates managed web views.

### Lock Notices

Lock a notice when your app decides its value, for example for an account type that must stay opted out of data sales. The person sees the toggle greyed out, and every button, Accept All and Reject All included, leaves the notice as it is.

**Opt the person out, then lock the notice.** Locking alone doesn't opt anyone out: it only freezes the current value, so a notice that is on by default would be locked on.

After `initialize` completes, and before you show the consent screen:

```swift
DispatchQueue.main.async {
    // 1. Link the account, if you use one
    Janus.setExternalId("user-123", fidesString: stringFromYourBackend)

    // 2. Opt the person out, unless they already are
    if Janus.consent["data_sales_and_sharing"] as? Bool != false {
        Janus.setConsent(
            values: ["data_sales_and_sharing": false],
            consentMethod: .externalProvider,
            saveToFides: true
        )
    }

    // 3. Lock the notice
    Janus.setDisabledNotices(["data_sales_and_sharing"])
}
```

**Three rules**

1. **Keep this order.** Linking a different account clears the opt-out and the lock, so link first.
2. **Make all three calls on the main thread,** as above. Otherwise they can run out of order, and the person can end up locked in instead of out.
3. **Do it on every launch and after every sign-in.** The lock isn't saved, and signing out or clearing consent removes it.

**Good to know**

- **To unlock,** pass an empty list. Each call replaces the previous list, and an open banner or modal updates at once.
- **What the lock covers:** the Janus banner and modal. It doesn't cover the TCF screen, web pages or your own consent screens.
- **Web views you manage yourself:** set `window.fides_overrides.fides_disabled_notices` to `Janus.disabledNotices` joined with commas, or to `","` when it's empty (FidesJS ignores an empty value). On `disabledNoticesUpdated`, set it again and call `Fides.init()`.
- **What can still change a locked notice:** your app, by calling `setConsent`, and synced choices when you link an account. App Tracking Transparency and the age signal can still turn one off.
- **`disabledNotices` in `JanusConfiguration` also sets the list,** but you still need to opt the person out. Linking a different account before `initialize` finishes clears it.
- **If you set `consentFlagType` to `.consentMechanism`,** compare with `"opt_out"` instead of `false` in step 2.

### Controlling Privacy Experience Display

By default, Janus will automatically show the privacy experience after successful initialization if `shouldShowExperience` returns true. You can control this behavior with the `autoShowExperience` configuration parameter.

#### Option 1: Automatic display (default)

```swift
// With autoShowExperience set to true (default), Janus will automatically
// show the privacy experience after initialization if shouldShowExperience is true
let config = JanusConfiguration(
    apiHost: "https://privacy-plus.yourhost.com",
    // Other parameters...
    autoShowExperience: true, // Default behavior
    consentFlagType: .boolean,
    consentNonApplicableFlagMode: .omit
)
```

#### Option 2: Manual control

```swift
// Disable automatic display by setting autoShowExperience to false
let config = JanusConfiguration(
    apiHost: "https://privacy-plus.yourhost.com",
    // Other parameters...
    autoShowExperience: false, // Prevent automatic display
    consentFlagType: .boolean,
    consentNonApplicableFlagMode: .omit
)

// Initialize Janus without showing the privacy experience immediately
Janus.initialize(config: config) { success, error in
    if success {
        // You can now decide when to show the experience
        
        // Check if the experience should be shown (based on consent status, etc.)
        if Janus.shouldShowExperience {
            // Show at the appropriate time in your app flow
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                if let rootVC = UIApplication.shared.windows.first?.rootViewController {
                    Janus.showExperience(from: rootVC)
                }
            }
        }
    }
}
```

### Region Detection and Access

JanusSDK provides methods to work directly with region detection and access the current region:

```swift
// Get the user's region by IP geolocation
Janus.getLocationByIPAddress { success, locationData, error in
    if success, let locationData = locationData {
        // Use the full location data
        let isoRegion = locationData.location // Format: "US-CA"
        let country = locationData.country    // Format: "US"
        let subRegion = locationData.region   // Format: "CA"
        let ipAddress = locationData.ip       // Format: "192.168.1.1"
        
        // Update UI with region information
        updateRegionUI(region: isoRegion ?? "")
    } else if let error = error {
        // Handle specific errors
        switch error {
        case let networkError as APIError.networkError:
            showNetworkError(networkError)
        case JanusError.invalidRegion:
            showLocationDetectionFailed()
        default:
            showGenericError()
        }
    }
}

// Access the current region being used by the SDK (after initialization)
let currentRegion = Janus.region
regionLabel.text = "Current Region: \(currentRegion)"
```

The `getLocationByIPAddress` method is particularly useful when:
- You want to show region information to users before showing a privacy experience
- You need to implement custom region selection UI based on detected region
- You want to give users the option to correct their detected region

The `region` property returns the region code that the SDK is currently using, which may come from:
- The region specified in the configuration during initialization
- The region detected via IP geolocation
- Empty string if no region has been determined yet

### TCF Experience Detection

The Janus SDK provides a property to check if the current privacy experience is a TCF (Transparency and Consent Framework) experience:

```swift
// Check if the current experience is a TCF experience
let isTCF = Janus.isTCFExperience

if isTCF {
    // Handle TCF-specific logic
    print("This is a TCF experience")
} else {
    // Handle non-TCF experience
    print("This is a standard privacy experience")
}
```

### IAB TCF Keys

In a TCF experience, Janus writes the `IABTCF_*` keys to `UserDefaults.standard` from the stored TC string, with `IABTCF_gdprApplies` 1. Outside a TCF experience it keeps the TC string and the other `IABTCF_*` keys and sets `IABTCF_gdprApplies` to 0, so ad SDKs stop applying the TC string. Janus sets the value for the experience it loads at every launch and every `initialize`, not only when the user saves:

| Experience for the region | `IABTCF_gdprApplies` |
|---|---|
| TCF | 1, with every `IABTCF_*` key rewritten from the stored TC string |
| Notice (banner and modal, modal, or consent form) | 0, with the TC string and the other keys kept |
| None: the fetch succeeds and the region has no experience, or only an overlay or Privacy Center experience | 0, with the TC string and the other keys kept |
| Headless | Unchanged, so your app's own consent UI can write the keys |
| The fetch fails (offline, or an error) | Unchanged |

- **Only once Janus has TCF state.** Janus writes 0 only once it has written `IABTCF_*` keys or holds a TC string. A user who was never in a TCF experience gets no `IABTCF_*` keys.
- **CMP keys with 0.** When Janus writes 0 and no `IABTCF_CmpSdkID` is stored, it also writes `IABTCF_CmpSdkID` and `IABTCF_CmpSdkVersion`.
- **Back in a TCF experience,** `IABTCF_gdprApplies` is 1 again with the same TC string, and the move back doesn't show the TCF experience again.
- **`clearConsent()`** removes every `IABTCF_*` key.

### WKWebView Integration

```swift
// Get an auto-syncing WebView instance
let webView = Janus.createConsentWebView()

// Load the WebView with an application that includes FidesJS
let request = URLRequest(url: URL(string: "https://your-fides-enabled-url.com")!)
webView.load(request)

// IMPORTANT: Release the WebView when you're done with it to prevent memory leaks
// This is typically done in deinit or when the view controller is being destroyed
Janus.releaseConsentWebView(webView)
```

⚠️ **Important:** Always call `releaseConsentWebView()` when you're done with a WebView to prevent memory leaks. WebKit's script message handlers require explicit cleanup, and failing to release the WebView properly can lead to resource issues.

FidesJS on the page needs a modern web engine: it uses `crypto.randomUUID` and `Object.hasOwn`, which WebKit has from iOS 15.4. On iOS 15.0 to 15.3, FidesJS fails at start-up and the page gets no consent.

#### Bidirectional Consent Sync & Loop Prevention

Janus WebViews are **bidirectional**: consent changes flow both ways between native storage and any FidesJS-powered page.

- **Native → Web**: When consent changes in native code (via the privacy experience, `clearConsent()`, or `setConsent()`), Janus injects an `UpdateConsent` message into all managed WebViews so FidesJS reflects the new state.
- **Web → Native**: When a user interacts with a FidesJS UI inside a managed WebView, the JS bridge (`window.JanusSDKBridge`) forwards the consent values back to native storage and fires a `JanusEvent` to all registered listeners.

**How loops are prevented:**

1. **Source exclusion** — When a consent update originates *from* a WebView, Janus propagates the change to all *other* managed WebViews but skips the source WebView. Programmatic calls (e.g. `setConsent()`) have no source WebView and propagate to all. The exception is a save the minor age signal turned back: Janus then sends its values to every managed WebView, the source included, and the bridge ignores the `FidesUpdated` events these Janus-sourced updates cause.
2. **FidesJS idempotency** — FidesJS does not re-dispatch a `FidesUpdated` event when the incoming consent values are identical to the current state. This prevents an echo from triggering a second round-trip back to native.

These two layers work together so that a WebView-initiated consent change does not bounce indefinitely between FidesJS and native code.

### Banner Mode

By default, Janus shows every non-TCF experience as a full-screen modal. Set `enableBannerMode: true` to show `banner_and_modal` experiences as a compact banner first, matching the layered banner on the web. The banner offers Reject All, Accept All, and a Manage preferences button that opens the full modal.

```swift
let config = JanusConfiguration(
    apiHost: "https://privacy-plus.yourhost.com",
    propertyId: "FDS-A0B1C2",
    enableBannerMode: true
)
```

When banner mode is on:

1. **The banner appears only while consent is still needed**, i.e. when `shouldShowExperience` is true. Once the user has made a choice, `showExperience` opens the full modal directly, so a "Privacy settings" link in your app skips the banner. Dismissing the banner with the close button saves each notice's default as implied consent (consent method `dismiss`) when the user has no saved consent yet. Implied consent doesn't count as a choice, so the banner resurfaces on the next `showExperience`, as it does on the web.
2. **Text and labels come from the experience config.** The banner uses `banner_title` and `banner_description`, falling back to `title` and `description`, and the button labels from the same translation.
3. **`layer1_button_options` picks the buttons.** `acknowledge`, or an experience whose notices are all notice-only, shows a single Acknowledge button. `opt_in_opt_out` and `gpc_conditional` show Reject All and Accept All (apps have no GPC signal).
4. **Notices served are recorded with `serving_component: banner`**, and the modal opened from the banner records `modal`.
5. **The close button dismisses only when the experience is dismissable.** A non-dismissable banner stays until the user makes a choice.

Other component types, including `modal` and TCF experiences, are unaffected by this flag.

### Apple App Tracking Transparency (ATT)

On iOS 14+, Apple requires apps to request permission before tracking users across apps and websites. Janus can handle the ATT dialog natively, automatically enforcing consent based on the user's response.

#### Enabling ATT

Set `enableATT: true` in `JanusConfiguration`. When enabled, Janus will present the system ATT permission dialog before showing the privacy experience. If the user denies or restricts tracking, all non-exempt privacy notices are pre-populated to opt-out and their toggles are locked.

```swift
let config = JanusConfiguration(
    apiHost: "https://privacy-plus.yourhost.com",
    propertyId: "FDS-A0B1C2",
    enableATT: true
)
```

Janus also re-checks the current ATT status on its own, so a user who changes tracking in the iOS Settings app doesn't have to wait for the next prompt:

1. **When Janus initializes and when the app returns to the foreground,** it reads the live status. If tracking is now denied or restricted, it switches non-exempt notices off in stored consent and in any open consent screen.
2. **When tracking is later allowed,** the toggles unlock, but Janus doesn't switch anything back on. The user opts in again themselves.

#### Required Info.plist Key

The system ATT dialog requires `NSUserTrackingUsageDescription` in your **app's** `Info.plist`. Janus cannot add this for you — the host app must include it:

```xml
<key>NSUserTrackingUsageDescription</key>
<string>We use this to deliver personalized content and measure ad performance.</string>
```

Without this key, calling `ATTrackingManager.requestTrackingAuthorization` will cause a crash at runtime.

#### ATT-Exempt Notices

By default, nearly all notices apply to ATT, meaning they are automatically opted-out when ATT is denied. The exception would be notices meant for informative purposes only, e.g. an "Essential" notice, which cannot be opted out of.

Aside from essential notices, a standard notice can be configured with `att_exempt` so that the notice is unaffected when ATT is denied, and the toggles remain interactive. This is configured within the Admin-UI.

### Minor Age Signal

From 2027, California's Digital Age Assurance Act (AB 1043) has app stores tell each app the user's age bracket. Once an app has that signal, the CCPA treats it as knowing the user's age, so it may not sell or share the data of a user under 16 (which includes targeted advertising) without opt-in. Janus can apply this for you: when the user is under 16, it opts every targeted-ads notice out before it shows an experience or reports consent.

**Requires Fides 3.3.0 or later.** With an older Fides server, Janus still applies the age signal on the device, but Fides saves its opt-outs without the `age_signal` and `parental_consent` reasons, and the FidesJS in your WebViews doesn't apply the bracket itself (Janus still turns back any opt-in those pages try to save).

#### Which notices it affects

Janus uses the notice's existing **GPC flag** (`has_gpc_flag`). In California a GPC-flagged notice is a sale, sharing, or targeted-ads notice, which is exactly what the rule restricts. Notice-only notices are never affected. There is nothing new to configure in the Admin UI.

#### How each bracket behaves

| Bracket | Opted out automatically | Toggle in the Janus UI | Accept All | Opting back in |
|---|---|---|---|---|
| `.under13` | Yes | Locked while off | Leaves these notices out | Your app records a parent's consent with `setConsent(..., consentMethod: .parentalConsent)` |
| `.age13To15` | Yes | Unlocked | Leaves these notices out | The user switches the individual toggle on |
| `.age16To17`, `.adult`, `.unknown` | No | Normal | Normal | n/a |

The opt-out does not count as the user's choice: it doesn't change the consent timestamps or method, so the experience still shows when it otherwise would. Janus opts each notice out **once**. It records which notices it has opted out, so a 13 to 15 year old who switches a notice back on keeps that choice across launches. When the bracket later moves to 16 or older, the toggles unlock, but Janus doesn't switch anything back on.

The opt-out is saved to Fides with the consent method `age_signal` (when `saveUserPreferencesToFides` is on), and a parent's opt-in with `parental_consent`, so the consent report shows why each change happened. A Fides server too old to know these methods rejects them, so Janus retries that save once without a method. The bracket itself never leaves the device and is never stored: Janus keeps it in memory and stores only the list of notices it opted out.

#### Source 1: Janus reads the age range from iOS

Set `enableAgeSignal: true`. During initialization Janus calls Apple's Declared Age Range API (`AgeRangeService.shared.requestAgeRange(ageGates: 13, 16, 18, in:)`) and waits for the answer before its completion handler runs and before any automatic display.

```swift
let config = JanusConfiguration(
    apiHost: "https://privacy-plus.yourhost.com",
    propertyId: "FDS-A0B1C2",
    enableAgeSignal: true
)
```

Three requirements:

1. **Entitlement.** Add the Declared Age Range capability in Xcode, or add the key to your app's entitlements file. Janus cannot add it for you:

   ```xml
   <key>com.apple.developer.declared-age-range</key>
   <true/>
   ```

2. **A visible screen.** iOS presents its own sheet over your top-most view controller. Initializing in `application(_:didFinishLaunchingWithOptions:)` is fine: if no screen is visible yet, Janus asks once the app becomes active, or when you call `showExperience(from:)`, using that view controller. It asks at most once per launch. Showing an experience, automatic or through `showExperience(from:)`, always waits for the answer. The initialize completion also waits for it, but if no screen appears within 5 seconds (for example, a launch in the background), it completes with the bracket still pending, and Janus applies the answer as soon as it arrives. If you pass a known bracket through `ageBracket` or `setAgeSignal`, Janus skips the prompt.
3. **iOS 26 or later.** On older iOS, or when the user declines to share, the bracket is `.unknown` and initialization completes normally. Once Janus asks, it waits at most 5 seconds, or, while Apple's sheet is on screen, until the user answers it (at most 1 minute); an answer that arrives later is still applied when it comes in, including to an open experience. If iOS reports a range that spans 13 or 16, Janus uses the youngest bracket it covers.

#### Source 2: your app passes the bracket

If your app already requests the age range for its own content gating, pass the result to Janus instead, so the user doesn't see a second system prompt:

```swift
// At initialization: applied right after the experience loads, before it shows
let config = JanusConfiguration(
    apiHost: "https://privacy-plus.yourhost.com",
    propertyId: "FDS-A0B1C2",
    ageBracket: .age13To15
)

// Or later, when your app learns the bracket
Janus.setAgeSignal(.age13To15)
```

When both sources are present, your app's bracket wins, because it may have information Janus lacks, such as a verified age. Passing `.unknown` hands the decision back to the iOS age range; with `enableAgeSignal` on, Janus asks iOS then if it hasn't yet this launch.

#### Ordering when the bracket arrives after initialization

`setAgeSignal` applies the bracket immediately, including to an open experience. However, Janus cannot close the gap before it arrives: with `autoShowExperience` on, the experience may already have shown, and ad SDKs may already have read consent. Because of this, an app that calls `setAgeSignal` after initialization should:

1. Set `autoShowExperience: false`.
2. Call `Janus.setAgeSignal(_:)` as soon as the bracket is known.
3. Then show the experience with `Janus.showExperience(from:)` and start any ad SDKs.

Likewise, create consent WebViews after the bracket is set, so each one starts with it.

#### Parental consent for a child under 13

Janus does not verify that a parent, rather than the child, gave consent. That check is your app's job. Once your app has it, record it:

```swift
Janus.setConsent(
    values: ["data_sales_and_sharing": true],
    consentMethod: .parentalConsent,
    saveToFides: true
)
```

Every other path (the Janus UI, Accept All, WebView updates, and `setConsent` with any other method) keeps an under-13 notice off. With `enableATT` on and tracking denied, the ATT lock still applies: a notice stays off if either lock applies.

#### WebViews

Managed WebViews, including the TCF experience, receive the bracket as the FidesJS `fides_age_signal` option in `fides_overrides`, set by the script Janus injects, and FidesJS applies the same locks. A bracket change reaches open WebViews through `window.Janus.updateFidesAgeSignal`. FidesJS reads this option only from overrides, never from URL parameters, so the page URL cannot change it.

The bracket reaches FidesJS through `window.fides_overrides`, so any script on the page you load can read it. Don't load third-party scripts, such as ad or analytics tags, that read `fides_overrides` on pages you show in Janus WebViews. Janus keeps the bracket out of embedded frames, but it can't hide it from the page itself.

Janus also checks consent that comes back from a WebView. For either minor bracket, a save from the page cannot switch on a restricted notice unless it is the user's own choice in the FidesJS modal: saving it, or a single notice's toggle. Everything else is turned back, including Accept All, a dismissed banner, a `fides_string`, the page's own `Fides.updateConsent` call, migrated consent, and GPC. An older FidesJS version therefore cannot bypass the rule, while a 13 to 15 year old's individual save in the FidesJS modal still goes through.

A page's FidesJS saves its own consent to Fides, under the page's own `fides_user_device_id`. When Janus turns back an opt-in from a WebView (for example, one saved by an older FidesJS, or before the page knew the bracket), it also saves that correction to Fides with consent method `age_signal`, under the page's device ID, so the record the page wrote is overwritten. It is sent only when `saveUserPreferencesToFides` is on, from its own retry queue, which never replaces a pending save of your app's own consent. If the page saves again and keeps a notice on that Janus allows (a 13 to 15 year old's own choice), a correction for that notice that hasn't been sent yet is dropped.

#### Your own WebViews

If you show FidesJS in a WebView Janus doesn't manage, pass it the bracket yourself: set `fides_age_signal` in `window.fides_overrides` to `Janus.webViewAgeSignal?.rawValue` before FidesJS loads, and re-initialize FidesJS with the new value on `ageSignalUpdated`. `webViewAgeSignal` is the bracket Janus gives its own WebViews, or `nil` while the age signal is off. The event carries no bracket, so forwarding Janus events to analytics doesn't share it.

```swift
let listenerId = Janus.addConsentEventListener { event in
    guard event.type == .AGE_SIGNAL_UPDATED else { return }
    let signal = Janus.webViewAgeSignal?.rawValue  // nil: age signal off
    // Pass `signal` to your page as fides_overrides.fides_age_signal
}
```


### Global Privacy Platform (GPP)

In a US notice experience with GPP enabled, Janus writes the IAB Global Privacy Platform (GPP) string and the `IABGPP_*` keys to `UserDefaults.standard`, so ad SDKs that read the IAB in-app keys get the user's US privacy choices. Janus builds the string on the device with the same code FidesJS uses on the web, with no network call.

#### Requirements

- **JanusSDK 1.5.0 or later.**
- **What 1.6.0 adds.** The default keys before a choice, the header-only keys when no section applies, a section with no notice mapped to it, and GPP section 2 in a TCF experience need JanusSDK 1.6.0 or later. Before that, Janus writes keys only after a choice, writes none when there is nothing to encode or in a TCF experience, and also encodes child notices; from 1.6.0 it encodes top-level notices only, as FidesJS does.
- **A notice experience with GPP enabled.** In the Admin UI, turn GPP on under **Settings** → **Consent framework** and map your US privacy notices to GPP fields, as you would for FidesJS. See [Configuring the Global Privacy Platform](https://www.ethyca.com/docs/consent/guides/configure-gpp-consent). There is nothing to turn on in the SDK: Janus writes the keys whenever the experience has GPP enabled.
- **TCF experiences.** Janus writes the `IABTCF_*` keys as before. When GPP is on and **Enable TC string** is on in the GPP settings, Janus also writes GPP section 2, built from the stored TC string as FidesJS builds it: `IABGPP_HDR_Sections` and `IABGPP_GppSID` are `2`, and `IABGPP_2_String` holds the section. These keys follow every `IABTCF_*` write, and `GPP_KEYS_UPDATED` fires once they are written. There are none before a TC string is stored, and Janus removes them on `clearConsent()` and when the stored consent expires. With **Enable TC string** off, Janus writes no `IABGPP_*` keys in a TCF experience.

#### What Janus writes

| Key | Value |
|---|---|
| `IABGPP_HDR_Version` | The GPP header version, such as `1` |
| `IABGPP_HDR_Sections` | The section IDs in the string, joined with `_`, such as `7` or `7_8`, and empty when no section applies |
| `IABGPP_HDR_GppString` | The full GPP string |
| `IABGPP_GppSID` | The section IDs that apply to this user, joined with `_`, or `-1` when no section applies |
| `IABGPP_<id>_String` | One key per section, holding that section's string, such as `IABGPP_7_String` |

Every value is a `String`. `Janus.fides_string` carries the same GPP string in its third part, so in a US experience without TCF it reads `,,<GPP string>`.

Beside the keys, Janus keeps bookkeeping entries of its own in `UserDefaults.standard` that record what it last wrote: `com.ethyca.janus.gpp_string_written`, `com.ethyca.janus.gpp_string_written_for`, and `com.ethyca.janus.gpp_refill_due` while a write is pending. Don't edit or remove them.

Janus writes the keys:

1. **After each change of choices**, once it has encoded them: a save in the Janus UI, `setConsent()`, `applyConsentString()`, a choice saved in a managed WebView, and an opt-out applied by the minor age signal.
2. **At launch, for a user who has already chosen**, once the experience is fetched, when the keys on the device are out of date: another SDK changed them, the app was killed before Janus wrote them, or the experience's GPP settings or the user's region changed.
3. **At launch, for a user who has not chosen yet**, when the experience gets the default keys: the keys FidesJS publishes before a choice, and Janus fires `GPP_KEYS_UPDATED`.

An experience gets the default keys when it has GPP on and either every top-level notice defaults to opted in or the experience's component is a modal, headless or consent form. A top-level notice that defaults to acknowledge doesn't count as opted in, and child notices aren't checked. The keys encode each notice's default, or the value a dismissed banner stored for it. Nothing is stored as a choice and the banner still shows. Janus writes no default keys while another consent tool's `IABGPP_*` keys are on the device, or while a version 1 `IABUSPrivacy_String` in the same storage records an opt-out of sale (its third character is `Y`). In any other case, the first keys appear when the user first saves. While the banner is due again because the experience has notices the user hasn't answered, the previous keys stay in place until the user answers.

Two things follow from the default keys:

1. **Keys on the device don't mean the user has chosen.** To tell whether they have, use `Janus.consentMetadata` or `shouldShowExperience`, not the presence of `IABGPP_*` keys. Expect `GPP_KEYS_UPDATED` at launch for a user who hasn't chosen.
2. **A minor's opt-outs follow the age signal.** When the age bracket arrives after `initialize` (through `setAgeSignal`), the default keys written at launch don't reflect it until then. If an SDK that reads the `IABGPP_*` keys starts before the bracket arrives, start it after `setAgeSignal` instead.

Janus removes the keys:

- **When choices change**, until the new ones are written, so the keys never describe a choice the user no longer holds.
- **When GPP is off in the experience.**
- **When you call `clearConsent()`**, when the stored consent expires after a year, and when the current experience is a TCF experience with **Enable TC string** off.
- **At a later launch where the default keys no longer apply**, for a user who has not chosen yet: Janus removes the keys it wrote.

With GPP on, Janus writes keys even when there is nothing to signal, as FidesJS does. When no GPP section applies to the user's region, the keys hold the header-only string `DBAA`: `IABGPP_HDR_GppString` is `DBAA`, `IABGPP_HDR_Sections` is empty, `IABGPP_GppSID` is `-1`, and there is no `IABGPP_<id>_String` key. When a section applies but no notice is mapped to it for the region, Janus writes that section with every notice field at its default, and the MSPA fields and the GPC subsection set. With GPP off, Janus writes no keys.

Janus never reads an `IABGPP_*` key as consent, whoever wrote it. Keys that another consent tool left on the device stay in place until the user's first choice in Janus replaces them, and outside a change of choices Janus only removes keys it wrote itself. When keys Janus wrote no longer match the string it stored (another SDK overwrote them, or the app was killed before Janus finished writing them), Janus removes them at the next launch and writes them again from the stored choices.

#### Read the keys

```swift
// The IABGPP_* keys on the device, empty when there are none
let gppValues = Janus.iabGPPValues
let gppString = gppValues["IABGPP_HDR_GppString"] as? String
```

`iabGPPValues` reports every `IABGPP_*` key in `UserDefaults.standard`, including keys another tool wrote. Ad SDKs read the same keys directly, so you only need it to inspect the keys or to pass them on yourself.

#### Wait for `GPP_KEYS_UPDATED`

Janus stores the choices first and writes the GPP keys just after: usually within a few milliseconds, and up to about a second for the first encode after launch, which starts the consent engine. When `setConsent()` returns, and when the `EXPERIENCE_SELECTION_UPDATED` event fires, the choices are stored and the GPP keys, and the GPP part of `Janus.fides_string`, are absent (Janus removes them when the choices change), or already the new ones if the write finished first. Read the keys, and refresh or reconfigure ads, on `GPP_KEYS_UPDATED`.

Register the listener before `initialize`, and read the keys once after `initialize` completes:

```swift
// 1. Register the listener before initialize, so it also hears the keys Janus writes at launch
let listenerId = Janus.addConsentEventListener { event in
    switch event.type {
    case .EXPERIENCE_SELECTION_UPDATED:
        // The choices are stored. The GPP keys may not be written yet: don't read them here.
        break
    case .GPP_KEYS_UPDATED:
        // The IABGPP_* keys now match the user's choices
        let gppString = Janus.iabGPPValues["IABGPP_HDR_GppString"] as? String
        print("GPP string: \(gppString ?? "none")")
        // Reload or reconfigure your ad SDKs here
    default:
        break
    }
}

// 2. Read the keys once initialize completes
Janus.initialize(config: config) { success, _ in
    guard success else { return }
    let gppString = Janus.iabGPPValues["IABGPP_HDR_GppString"] as? String
    print("GPP string at launch: \(gppString ?? "none")")
}
```

You need both at launch. When the stored keys are already current, Janus doesn't write them and no event fires, so the read after `initialize` is how you get them. When they are out of date at launch, the read after `initialize` may be empty, or may still hold the keys from before the change; when Janus rewrites them, the new keys arrive with `GPP_KEYS_UPDATED`. They are already gone when another SDK changed them or the app was killed before they were written, and they are still the previous ones when the experience's GPP settings or the user's region changed.

What to know about the event:

- **It carries no detail.** Read `Janus.iabGPPValues` or `Janus.fides_string` when it fires.
- **It fires on the main thread**, after the update event of the change it encodes: `EXPERIENCE_SELECTION_UPDATED`, or `CONSENT_UPDATED_FROM_WEBVIEW` for a choice saved in a managed WebView.
- **It fires each time Janus writes keys**: after a change of choices, an applied consent string, or a rewrite at launch. The new string can equal the previous one.
- **It doesn't fire when the keys are removed**, or at a launch where the stored keys were already current. In particular, `clearConsent()` removes the keys without the event: refresh or reconfigure your ad SDKs yourself after clearing.

#### Apply a consent string from another source

`applyConsentString(_:completion:)` takes a consent string with a GPP part, such as a signed-in user's choice saved on your server or the `IABGPP_HDR_GppString` another consent tool left, decodes it against the current experience, and sets the notice choices from it. It is the only call that decodes a string: `setConsent()` never does, and in a notice experience it doesn't store the GPP part of a string you pass it.

```swift
// A consent string (TC,AC,GPP) or a GPP string alone. This sample is a placeholder
// US National (section 7) string: it applies only to an experience that maps that section
Janus.applyConsentString("DBABLA~BEAQAAAAAABY.QA") { result in
    switch result {
    case .applied(let clampedNoticeKeys):
        // Stored. clampedNoticeKeys lists the notices that weren't stored as decoded
        print("Applied; not stored as decoded: \(clampedNoticeKeys)")
    case .unchanged:
        print("The string matches the stored choices")
    case .discarded:
        print("Not applied: a choice was saved or consent cleared while the string was decoded, or the engine failed")
    case .invalid:
        print("Not applied: no GPP part this experience can read")
    @unknown default:
        break
    }
}
```

The string must carry a section that the current experience maps: the sample above returns `.invalid` in an experience for a state section such as US-UT. To get a test string for your experience, save a choice in the Janus UI on another install and read its `IABGPP_HDR_GppString`.

| Result | Meaning |
|---|---|
| `.applied(clampedNoticeKeys:)` | The decoded choices were stored with the `external_provider` consent method and sent to Fides (unless `saveUserPreferencesToFides` is off), and `EXPERIENCE_SELECTION_UPDATED` fired. Janus then writes its own GPP keys from the new choices and fires `GPP_KEYS_UPDATED`. `clampedNoticeKeys` names the notices stored differently from the string: an opt-in that a consent lock kept off (the minor age signal, or App Tracking Transparency when `enableATT` is on and tracking is denied), or a notice-only notice, which stays on. |
| `.unchanged` | The decoded choices, after consent locks such as the minor age signal, equal the stored ones, so nothing was stored and no event fired. |
| `.discarded` | Nothing was stored: a choice was saved (by the user, by a WebView, including a GPC save, or by the App Tracking Transparency opt-out), consent was cleared or the experience changed while the string was being decoded, or the consent engine failed or was unavailable. A dismissed banner doesn't discard it: the decoded choices replace the implied consent the dismissal stored. |
| `.invalid` | Nothing was stored: the string has no GPP part, is malformed, or sets no notice this experience maps; no experience is loaded (call it after `initialize` completes); or the current experience is a TCF experience. |

How it works:

- **Only mapped notices change.** Each notice the experience maps to a GPP field is set from the string. Other notices keep their stored values. Fields that no notice in this experience maps are not carried over, because Janus writes its own string from the resulting choices.
- **The string wins over stored consent.** There is no timestamp comparison. Pass only a string from a source your app trusts, never one taken from a link, and call it once rather than at every launch, since each call overrides what the user has chosen since.
- **The completion runs on the main queue**, after the call returns.

#### WebViews

Pages in managed WebViews (`createConsentWebView()`) build their own GPP string with FidesJS. Janus gives them the notice choices, and every consent string it gives a page, in a TCF experience too, has its GPP part removed, so a push from Janus never replaces the page's own string. Load FidesJS with `gpp=true` on pages that need the GPP API. A choice saved in a page reaches Janus as notice choices, and Janus then writes its own keys from them.

The page's string and the app's are built by the same code from the same choices. They differ in one case only:

- **Global Privacy Control.** The app has no GPC signal, so Janus always encodes it as off. A page whose browser sends GPC builds a different string.

In a TCF experience, the TCF screen also opens with the stored string without its GPP part, and the page builds its own GPP string from the TC part. When the user saves, Janus stores the string the TCF page builds, GPP part included.

#### Migrate from another consent tool

The `IABGPP_*` keys your previous consent tool wrote stay on the device until the user's first choice in Janus, and Janus writes no default keys while they are there, so they keep signalling that user's earlier choice. To carry the choice into Janus itself, so that the experience shows it and later saves keep it, apply the old string once, for users who haven't chosen in Janus yet:

```swift
let migratedFlag = "com.example.app.gppMigrated"  // your app's own flag
let defaults = UserDefaults.standard

// 1. Before initialize, read the string the previous tool left
let previousGPPString = defaults.bool(forKey: migratedFlag) ? nil : defaults.string(forKey: "IABGPP_HDR_GppString")

// 2. Initialize without showing the experience, so it can show the carried-over choice
let config = JanusConfiguration(
    apiHost: "https://privacy.example.com",
    propertyId: "FDS-A0B1C2",
    autoShowExperience: false
)

Janus.initialize(config: config) { success, error in
    guard success else { return }
    // 3. Skip a user who has already chosen in Janus, whose choice the old string would override,
    // and a string Janus wrote itself, the defaults it writes before a choice
    let metadata = Janus.consentMetadata
    let hasChosenInJanus = metadata.updatedAt != nil && !ConsentMethod.from(metadata.consentMethod).isImplied
    let janusGPPPart = Janus.fides_string.split(separator: ",", omittingEmptySubsequences: false).dropFirst(2).first.map(String.init)
    guard let previousGPPString, !hasChosenInJanus, previousGPPString != janusGPPPart else {
        defaults.set(true, forKey: migratedFlag)
        // The initialize completion can run on a background queue: show UI from the main queue
        DispatchQueue.main.async { showExperienceIfNeeded() }
        return
    }
    // 4. Apply it once, whatever the result: a later call would override the user's newer choices
    Janus.applyConsentString(previousGPPString) { _ in
        // applyConsentString completes on the main queue
        defaults.set(true, forKey: migratedFlag)
        showExperienceIfNeeded()
    }
}

func showExperienceIfNeeded() {
    guard Janus.shouldShowExperience,
          let viewController = UIApplication.shared.connectedScenes
              .compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController })
              .first else { return }
    Janus.showExperience(from: viewController)
}
```

The two checks after `initialize` keep the string from overriding what Janus already holds:

1. **A choice the user made in Janus.** Janus wrote no `IABGPP_*` keys before 1.5.0, so an app that moved to Janus earlier can still hold the previous tool's keys for users who have since chosen in Janus, and `applyConsentString` lets the string win over stored consent. Only the implied consent a dismissed banner stores doesn't count as a choice.
2. **Janus's own keys.** From 1.6.0, Janus writes default keys at launch for a user who hasn't chosen. A string equal to the GPP part of Janus's own fides string came from Janus, not from the previous tool, and applying it would record those defaults as the user's choice.

The sample sets the flag either way. In INCLUDE mode (`consentNonApplicableFlagMode`), the notice-only consent Janus stores during `initialize` carries a timestamp and the `acknowledge` method, so the first check counts it as a choice and the migration is skipped: the user keeps the previous tool's keys until their first save in Janus. A minor's age-signal opt-outs stay in place: `applyConsentString` doesn't turn on a notice the age signal keeps off.

Only the fields this experience maps to notices are carried over. Once the string is applied, Janus writes its own keys from the resulting choices, replacing the previous tool's.

After `.applied`, `shouldShowExperience` usually stays true: the notices the string doesn't map, notice-only ones included, have no stored choice yet. So the user sees the experience once, with the carried-over choices preselected, and saving it records them.

#### Privacy notes

- Every SDK in your app can read the `IABGPP_*` keys, not only ad SDKs, and those SDKs may send the string on with their requests.
- The Global Privacy Control flag is always off in the app's string.
- The GPP string is not sent to Fides. Fides stores the notice preferences, and the string is a local encoding of them.
- No GPP field is set from the minor age signal's bracket. A minor's string differs from an adult's only through the notices the age signal opted out, which an adult could opt out of too.

#### Troubleshooting

| What you see | Why, and what to do |
|---|---|
| `iabGPPValues` is empty right after `setConsent()` or in an `EXPERIENCE_SELECTION_UPDATED` listener | Janus removes the keys when the choices change and writes the new ones just after. Read them on `GPP_KEYS_UPDATED`. |
| `iabGPPValues` is empty, or still holds the previous keys, right after `initialize` completes, for a user who has already chosen | Janus is rewriting the keys at launch. They are empty when another SDK changed them or the app was killed before they were written. When the experience's GPP settings or the user's region changed, the keys from before the change stay until the new ones are written. Either way the new keys arrive with `GPP_KEYS_UPDATED` shortly after, so register the listener before `initialize`. While a banner waits on notices the user hasn't answered, the previous keys stay until the user answers. |
| `IABGPP_GppSID` is `-1` and `IABGPP_HDR_GppString` is `DBAA` | No GPP section applies to the user's region. Check `Janus.region`. |
| Every notice field in the section is 0 (not applicable) after the user saves | No notice is mapped to a GPP field for the user's region. Check the notice mappings in the Admin UI. |
| No `IABGPP_*` keys after the user saves | The experience is a TCF experience with **Enable TC string** off, or GPP is off in it. Check the experience's GPP settings in the Admin UI. |
| No keys on a fresh install | A fresh install gets no keys until the user first saves in three cases: the experience doesn't get the default keys (it is a TCF experience, GPP is off in it, or a top-level notice doesn't default to opted in and the experience's component isn't a modal, headless or consent form), another consent tool's `IABGPP_*` keys are on the device, or `IABUSPrivacy_String` records an opt-out of sale. Otherwise the default keys arrive with `GPP_KEYS_UPDATED` shortly after `initialize` completes, so register the listener before `initialize`. |
| `GPP_KEYS_UPDATED` doesn't fire at launch | The keys already matched the stored choices, or the default keys written at a previous launch, so Janus didn't write them. Read `iabGPPValues` after `initialize` completes. |
| `GPP_KEYS_UPDATED` doesn't fire after `clearConsent()` | Clearing removes the keys without the event. Refresh or reconfigure your ad SDKs yourself after clearing. |
| Keys from your previous consent tool are still there | Janus leaves other tools' keys alone until the user's first choice in Janus. See [Migrate from another consent tool](#migrate-from-another-consent-tool). |
| A warning starting `GPP refill failed:`, or an error starting `Consent string engine unavailable:` | The consent engine couldn't encode the choices, or didn't answer in time, which can happen at the engine's first start on a slow device just after it boots. The choices are stored and sent as usual, the keys stay absent, and Janus writes them at the next change of choices or the next launch. The log line names the reason and never carries consent values. Set a `JanusLogger` before `initialize` to see it. |
| `applyConsentString` returns `.invalid` | It ran before `initialize` completed, the experience is a TCF experience, or the string has no GPP part this experience maps. A GPP string starts with `DB` and uses only letters, digits, `-`, `_`, `~` and `.`. |
