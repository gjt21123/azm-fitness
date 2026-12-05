/// The support channel (PAR1-Q6, D-056): "Tell us what you want" on Home
/// and Search, and PF6's settings rows, open a `mailto:` to this address.
///
/// **PLACEHOLDER (PF4-F01):** the owner has not confirmed a monitored
/// support mailbox. The value matches the address Settings → About already
/// shows (`settingsAboutSupportValue`), so the two never disagree; replace
/// both together once the owner names the real address.
library;

/// The support e-mail address. Placeholder until the owner confirms it.
const String supportEmailPlaceholder = 'support@azm.app';

/// A `mailto:` link to [supportEmailPlaceholder] with [subject].
Uri supportMailtoUri({required String subject}) => Uri(
  scheme: 'mailto',
  path: supportEmailPlaceholder,
  query: 'subject=${Uri.encodeComponent(subject)}',
);
