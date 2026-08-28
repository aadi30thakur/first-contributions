import SwiftUI

struct LoginScreen: View {
    @Environment(\.odTheme) private var theme
    @ObservedObject var authViewModel: AuthViewModel

    let onSignedIn: () -> Void
    let onSkip: () -> Void

    var body: some View {
        let auth = authViewModel.state
        ZStack {
            Color(theme.background).ignoresSafeArea()
            VStack(spacing: 0) {
                // Brand
                VStack(spacing: 0) {
                    Spacer()
                    ODVectorIcon(kind: .dash, size: 68, lineWidth: 1.7)
                        .foregroundStyle(Color(theme.onPrimaryContainer))
                        .frame(width: 132, height: 132)
                        .background(Color(theme.primaryContainer))
                        .clipShape(Circle())

                    Spacer().frame(height: 30)

                    HStack(spacing: 9) {
                        Text("OpenDash")
                            .font(ODFont.mono(32, .bold))
                            .tracking(0.16)
                            .foregroundStyle(Color(theme.onBackground))
                        Circle().fill(Color(theme.primary)).frame(width: 8, height: 8)
                    }

                    Spacer().frame(height: 12)

                    Text("Your ride's co-pilot.\nRoutes to the dash, eyes on the road.")
                        .font(ODFont.sans(14))
                        .lineSpacing(6)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Color(theme.onSurfaceVariant))
                        .frame(maxWidth: 250)
                    Spacer()
                }
                .frame(maxWidth: .infinity)

                // Auth
                VStack(spacing: 0) {
                    if let error = auth.error {
                        Text(error)
                            .font(ODFont.sans(13))
                            .foregroundStyle(Color(theme.error))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.bottom, 12)
                    }

                    // Google sign-in only when a cloud backend is configured (bring-your-own-project).
                    if auth.syncAvailable {
                        Button {
                            Task { await authViewModel.signInWithGoogle() }
                        } label: {
                            HStack(spacing: 12) {
                                Text("G")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(Color(red: 0.259, green: 0.522, blue: 0.957))
                                Text(auth.loading ? "Signing in…" : "Continue with Google")
                                    .font(ODFont.sans(15, .medium))
                                    .foregroundStyle(Color(auth.loading ? theme.onSurfaceVariant : theme.onPrimary))
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 56)
                            .background(Color(auth.loading ? theme.surfaceContainerHigh : theme.primary))
                            .clipShape(RoundedRectangle(cornerRadius: ODShape.button, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(auth.loading)

                        Spacer().frame(height: 14)
                    }

                    // Always available: use the app locally without an account (no sync).
                    Button(action: onSkip) {
                        Text(auth.syncAvailable ? "Continue without signing in" : "Continue")
                            .font(ODFont.sans(15, .semibold))
                            .foregroundStyle(Color(auth.loading ? theme.onSurfaceVariant : theme.onSurface))
                            .frame(maxWidth: .infinity)
                            .frame(height: 56)
                            .overlay(
                                RoundedRectangle(cornerRadius: ODShape.button, style: .continuous)
                                    .stroke(Color(theme.outline), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(auth.loading)

                    Spacer().frame(height: 18)

                    HStack(spacing: 7) {
                        Circle().fill(Color(theme.onSurfaceVariant)).frame(width: 5, height: 5)
                        Text(
                            auth.syncAvailable
                                ? "Sign in to sync across devices · data stays local otherwise"
                                : "Local only · add a Firebase project to sync across devices"
                        )
                        .font(ODFont.sans(12.5))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Color(theme.onSurfaceVariant))
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.bottom, 40)
            }
            .padding(.horizontal, 22)
        }
        .onChange(of: authViewModel.state.isSignedIn) { _, signedIn in
            if signedIn { onSignedIn() }
        }
        .onAppear {
            if authViewModel.state.isSignedIn { onSignedIn() }
        }
    }
}
