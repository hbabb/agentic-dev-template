# Host coordination of authorized phases

This decision supersedes the orchestration restriction in ADR 0001 under
the owner's explicit workflow assignment. Retain sequential Docker roles,
one development image, independent acceptance tests and separate logins.

The trusted host owns Git and GitHub. A Python standard-library coordinator
behind Just keeps a private journal and disposable clones outside the checkout.
This lets it validate all intermediate trees and sign with the existing host
configuration without sharing credentials or changing unrelated local work.

Architecture documents use read-only proposals. Executable policy comes from
the trusted coordinator. The owner approves material decisions and merges.
A failed check, missing signature or incomplete review prevents publication.
