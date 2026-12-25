import CryptoKit
import StoreKit
import SwiftUI

/// Tracks whether the one-time "Unlimited Projects" purchase has been made, or a coupon code
/// redeemed. The first project is free; creating more requires one or the other.
@Observable
final class PurchaseManager {
    /// Product ID of the non-consumable purchase that unlocks unlimited projects.
    /// Must match the In-App Purchase set up in App Store Connect (and the local StoreKit file).
    static let unlimitedProjectsID = "com.cassidypangellpersonalteam.Acorn.unlimitedProjects"

    /// How many projects can be created without purchasing.
    static let freeProjectLimit = 1

    /// SHA-256 of the coupon code that unlocks everything, so the code itself isn't stored
    /// as readable text in the app.
    private static let couponCodeHash = "1aa0679e0634b14db32ccffa95d541b53dc50df0d05a28082c6a73da454232d8"
    private static let redeemedCouponKey = "hasRedeemedCoupon"

    /// Whether unlimited projects have been purchased through the App Store.
    private var hasPurchased = false
    /// Whether a valid coupon code has been entered on this device (saved across launches).
    private var hasRedeemedCoupon = UserDefaults.standard.bool(forKey: redeemedCouponKey) {
        didSet { UserDefaults.standard.set(hasRedeemedCoupon, forKey: Self.redeemedCouponKey) }
    }

    /// Whether every paid feature is unlocked, by purchase or coupon code.
    var hasUnlimitedProjects: Bool {
        hasPurchased || hasRedeemedCoupon
    }

    /// Unlocks everything if `code` is the coupon code (ignoring case and surrounding spaces).
    /// Returns whether the code was valid.
    @discardableResult
    func redeem(code: String) -> Bool {
        let normalized = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let hash = SHA256.hash(data: Data(normalized.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        guard hash == Self.couponCodeHash else { return false }
        hasRedeemedCoupon = true
        return true
    }

    /// Whether a new project can be created when `projectCount` projects already exist.
    func canCreateProject(existingCount projectCount: Int) -> Bool {
        hasUnlimitedProjects || projectCount < Self.freeProjectLimit
    }

    /// Checks current entitlements, then keeps listening for new or revoked purchases
    /// (including ones made on other devices or approved later through Ask to Buy).
    /// Runs until the calling task is cancelled.
    func observeTransactions() async {
        await refreshEntitlements()
        for await update in Transaction.updates {
            if case .verified(let transaction) = update {
                await transaction.finish()
            }
            await refreshEntitlements()
        }
    }

    /// Re-reads the user's current entitlements from StoreKit.
    func refreshEntitlements() async {
        var isUnlocked = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.unlimitedProjectsID,
               transaction.revocationDate == nil {
                isUnlocked = true
            }
        }
        hasPurchased = isUnlocked
    }
}

/// Explains the purchase and offers it, with a Restore option for people who already bought it.
/// Dismisses itself once the purchase has gone through (bought or restored).
struct UnlockProjectsView: View {
    let purchases: PurchaseManager

    @Environment(\.dismiss) private var dismiss
    @State private var isEnteringCode = false
    @State private var code = ""
    @State private var isShowingInvalidCode = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)

                VStack(spacing: 8) {
                    Text("Unlock Unlimited Projects")
                        .font(.title2.bold())
                    Text("Your first project is free. Make a one-time purchase to create as many projects as you like. Purchasing this app supports the developer.")
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)

                ProductView(id: PurchaseManager.unlimitedProjectsID)
                    .productViewStyle(.compact)

                Button("Restore Purchases") {
                    Task {
                        // Asks the App Store for this Apple Account's past purchases.
                        try? await AppStore.sync()
                        await purchases.refreshEntitlements()
                    }
                }
                .font(.footnote)

                Button("Redeem Coupon Code") {
                    isEnteringCode = true
                }
                .font(.footnote)

                Spacer(minLength: 0)
            }
            .padding()
            .onInAppPurchaseCompletion { _, result in
                if case .success(.success) = result {
                    await purchases.refreshEntitlements()
                }
            }
            .alert("Redeem Coupon Code", isPresented: $isEnteringCode) {
                TextField("Code", text: $code)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Redeem") {
                    // A valid code unlocks everything, which closes this screen.
                    if !purchases.redeem(code: code) {
                        isShowingInvalidCode = true
                    }
                    code = ""
                }
                Button("Cancel", role: .cancel) {
                    code = ""
                }
            } message: {
                Text("Enter your code to unlock all features.")
            }
            .alert("Invalid Code", isPresented: $isShowingInvalidCode) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("That code isn't valid. Check it and try again.")
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") {
                        dismiss()
                    }
                }
            }
        }
        // Covers both buying and restoring.
        .onChange(of: purchases.hasUnlimitedProjects) { _, isUnlocked in
            if isUnlocked { dismiss() }
        }
    }
}
