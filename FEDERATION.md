# Federation

## Supported federation protocols and standards

- [ActivityPub](https://www.w3.org/TR/activitypub/) (Server-to-Server)
- [WebFinger](https://webfinger.net/)
- [Http Signatures](https://datatracker.ietf.org/doc/html/draft-cavage-http-signatures)
- [NodeInfo](https://nodeinfo.diaspora.software/)

## Supported FEPs

- [FEP-67ff: FEDERATION.md](https://codeberg.org/fediverse/fep/src/branch/main/fep/67ff/fep-67ff.md)
- [FEP-f1d5: NodeInfo in Fediverse Software](https://codeberg.org/fediverse/fep/src/branch/main/fep/f1d5/fep-f1d5.md)
- [FEP-0151: NodeInfo in Fediverse Software (2025 edition)](https://codeberg.org/fediverse/fep/src/branch/main/fep/0151/fep-0151.md)
- [FEP-2677: Identifying the Application Actor](https://codeberg.org/fediverse/fep/src/branch/main/fep/2677/fep-2677.md)
- [FEP-ee3a: Exif metadata support](https://codeberg.org/fediverse/fep/src/branch/main/fep/ee3a/fep-ee3a.md)
- [FEP-1311: Media Attachments](https://codeberg.org/fediverse/fep/src/branch/main/fep/1311/fep-1311.md)
- [FEP-eb48: Hashtags](https://codeberg.org/fediverse/fep/src/branch/main/fep/eb48/fep-eb48.md)

### Partial support

- [FEP-7628: Move actor](https://codeberg.org/fediverse/fep/src/branch/main/fep/7628/fep-7628.md) — Vernissage sends and receives `Move` activities initiated by the old account (push mode). Before transferring followers, it checks that the new account lists the old account in `alsoKnownAs` and that the old account points to the new one via `movedTo`. Migrations initiated by the new account (pull mode) are unsupported.
- [FEP-9098: Custom emojis](https://codeberg.org/fediverse/fep/src/branch/main/fep/9098/fep-9098.md) — Vernissage downloads custom emoji from incoming posts and updates when the `Emoji` tag includes both an `id` and an `icon.url`. It skips emoji without an `id`, which the proposal makes optional.

### Related conventions

- **Profile fields** — Vernissage publishes and imports custom profile fields as `PropertyValue` attachments with `name` and `value`. [FEP-fb2a: Actor metadata](https://codeberg.org/fediverse/fep/src/branch/main/fep/fb2a/fep-fb2a.md) specifies `Note` with `name` and `content` for key-value fields and `Link` with `href` for links.

## ActivityPub in Vernissage

Vernissage largely follows the ActivityPub server-to-server specification but it makes uses of some non-standard extensions, some of which are required for interacting with Vernissage at all.

- [Supported ActivityPub vocabulary](https://docs.joinvernissage.org/documentation/vernissageserver/activitypub)

### Required extensions

#### WebFinger

In Vernissage, users are identified by a `username` and `domain` pair (e.g., `mczachurski@vernissage.photos`).
This is used both for discovery and for unambiguously mentioning users across the fediverse.

As a result, Vernissage requires that each ActivityPub actor uniquely maps back to an `acct:` URI that can be resolved via WebFinger.

- [WebFinger information and examples](https://docs.joinvernissage.org/documentation/vernissageserver/webfinger)

#### HTTP Signatures

In order to authenticate activities, Vernissage relies on HTTP Signatures, signing every `POST` and `GET` request to other ActivityPub implementations on behalf of the user authoring an activity (for `POST` requests) or an actor representing the Vernissage server itself (for most `GET` requests).

Vernissage requires all `POST` requests to be signed, and MAY require `GET` requests to be signed, depending on the configuration of the Vernissage server.

- [HTTP Signatures information and examples](https://docs.joinvernissage.org/documentation/vernissageserver/httpsecurity)

### Optional extensions

- [geonameId](https://joinvernissage.org/ns#geonameId)
- [exif](https://joinvernissage.org/ns#exif)

## Additional documentation

- [Vernissage documentation](https://docs.joinvernissage.org/)
