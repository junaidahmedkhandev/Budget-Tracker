import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'email_link.g.dart';

/// The pages an email link opens (`{LinkBaseUrl}/<page>#u=<userId>&t=<token>`,
/// PLAN §10.2). The app serves the same paths as the website will (2F).
enum EmailLinkPage {
  verifyEmail('verify-email'),
  resetPassword('reset-password'),
  confirmEmail('confirm-email'),
  revertEmail('revert-email'),
  restoreAccount('restore-account');

  new(this.path);

  /// The path segment, without a slash.
  final String path;

  /// The app's route for this page.
  String get route => '/$path';

  /// The page whose route is [path] (one segment, with or without a trailing
  /// slash), or null.
  static EmailLinkPage? ofPath(String path) {
    final segments = [
      for (final segment in path.split('/'))
        if (segment.isNotEmpty) segment,
    ];
    if (segments.length != 1) {
      return null;
    }
    for (final page in values) {
      if (page.path == segments.single) {
        return page;
      }
    }
    return null;
  }
}

/// An email link's page, user ID and token. The token is a secret: it's
/// kept in memory only, for one call, and never printed ([toString] names
/// the page only).
@immutable
final class EmailLink {
  const new({
    required this.page,
    required this.userId,
    required this.token,
    this.pasted = false,
  });

  final EmailLinkPage page;
  final String userId;
  final String token;

  /// Pasted by the user, so the clipboard is emptied once it's used.
  final bool pasted;

  static final _uuid = RegExp(
    '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
    r'[0-9a-fA-F]{12}$',
  );
  static final _token = RegExp(r'^[A-Za-z0-9_-]{1,1024}$');

  /// The link in [uri], or null when it isn't one: an `http` or `https` URL
  /// whose path is one page and whose fragment has a UUID `u` and a
  /// base64url `t`. The host isn't checked: the server checks the token.
  static EmailLink? fromUri(Uri uri, {bool pasted = false}) {
    if ((uri.scheme != 'http' && uri.scheme != 'https') || !uri.hasAuthority) {
      return null;
    }
    return _parts(uri, pasted: pasted);
  }

  /// The link in a location the router got from the platform: the whole URL
  /// ([fromUri]), or only its path and fragment
  /// (`/<page>#u=<userId>&t=<token>`), the form Android embeddings sent
  /// before flutter/engine#41836. Flutter 3.50.1's sends the whole URL
  /// (`intent.getData().toString()`); both are taken, with the same checks.
  /// Anything else (another scheme, a host without a scheme, a relative
  /// path) is refused.
  static EmailLink? fromLocation(Uri location) {
    if (location.hasScheme || location.hasAuthority) {
      return fromUri(location);
    }
    if (!location.path.startsWith('/')) {
      return null;
    }
    return _parts(location, pasted: false);
  }

  static EmailLink? _parts(Uri uri, {required bool pasted}) {
    final page = EmailLinkPage.ofPath(uri.path);
    if (page == null || !uri.hasFragment) {
      return null;
    }
    final Map<String, String> parts;
    try {
      parts = Uri.splitQueryString(uri.fragment);
    } on FormatException {
      return null;
    }
    final userId = parts['u'];
    final token = parts['t'];
    if (userId == null ||
        token == null ||
        !_uuid.hasMatch(userId) ||
        !_token.hasMatch(token)) {
      return null;
    }
    return EmailLink(page: page, userId: userId, token: token, pasted: pasted);
  }

  /// A link pasted by the user: surrounding spaces and angle brackets (as
  /// some email apps copy it) are ignored.
  static EmailLink? fromPastedText(String text) {
    var trimmed = text.trim();
    if (trimmed.startsWith('<') && trimmed.endsWith('>')) {
      trimmed = trimmed.substring(1, trimmed.length - 1).trim();
    }
    if (trimmed.isEmpty || trimmed.contains(RegExp(r'\s'))) {
      return null;
    }
    final uri = Uri.tryParse(trimmed);
    return uri == null ? null : fromUri(uri, pasted: true);
  }

  @override
  String toString() => 'EmailLink(${page.path})';
}

/// The email link waiting for its screen, in memory only (never in the
/// database, the route, the router's history or state restoration). The
/// router puts it here as the link arrives; the link's screen takes it.
class PendingEmailLink {
  EmailLink? _link;

  /// The link that arrived; [take] reads it, once.
  // ignore: avoid_setters_without_getters
  set link(EmailLink? link) => _link = link;

  /// The link for [page], once: it's removed either way.
  EmailLink? take(EmailLinkPage page) {
    final link = _link;
    _link = null;
    return link?.page == page ? link : null;
  }
}

@Riverpod(keepAlive: true)
PendingEmailLink pendingEmailLink(Ref ref) => PendingEmailLink();

/// The router's first step (2C plan §2.1): when a location is a link page
/// carrying more than its path (the fragment with the token, a query, the
/// scheme and host of a deep link), the link goes to [pending] and the
/// router goes to the bare path instead, before any page is built. Returns
/// that path, or null when there's nothing to remove.
String? captureEmailLink(Uri location, PendingEmailLink pending) {
  final page = EmailLinkPage.ofPath(location.path);
  if (page == null) {
    return null;
  }
  final bare =
      !location.hasScheme &&
      !location.hasAuthority &&
      !location.hasQuery &&
      !location.hasFragment &&
      location.path == page.route;
  if (bare) {
    return null;
  }
  pending.link = EmailLink.fromLocation(location);
  return page.route;
}
