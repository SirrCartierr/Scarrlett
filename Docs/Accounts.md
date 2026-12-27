# Account setup and recovery

The Mac client uses a direct Supabase Auth PKCE exchange through ASWebAuthenticationSession. It checks provider availability when Account opens. Google identifies the listener. Public music and lyric lookups do not receive the Supabase session.

## Configure a development project

1. Use a dedicated Supabase project. Apply [the migration](../supabase/migrations/202612220001_scarrlett.sql) and then [the profile migration](../supabase/migrations/202612280001_profiles.sql) once. Run [the isolation test](../Tests/SyncIsolation.sql) as an administrator in a disposable test database. It rolls back the test records.
2. For a fork, set your project URL and client publishable key in [Cloud.swift](../Sources/Cloud.swift). Choose a distinct bundle ID, callback scheme, Keychain service and application-support directory. Never ship an admin key, database password or OAuth client secret.
3. In Google Auth Platform, use an external app in Testing and add only the intended test users. Choose basic identity scopes. Create a Web application OAuth client and register the exact HTTPS callback from Supabase, `https://<project-ref>.supabase.co/auth/v1/callback`. Configure that client ID and secret only on the Supabase Google provider. Keep nonce checks enabled. Disable unused sign-in methods before opening access.
4. Add `com.sirrcartierr.scarrlett://oauth/return` as an exact allowed redirect for the official Mac app. A fork should use its own scheme. The Google HTTPS callback and Mac return address serve separate steps. See [Google login with Supabase](https://supabase.com/docs/guides/auth/social-login/auth-google) and [redirect URLs](https://supabase.com/docs/guides/auth/redirect-urls).
5. Verify the full path with two Google test accounts and two clean Mac profiles before promoting a release. Check cancellation, reauthentication, offline edits and the same email after a fresh install. Never capture tokens or full return URLs in a test report.

## Storage and failure recovery

Guest records use `Application Support/Scarrlett/Library.sqlite`. Each account gets a separate directory and preferences suite. The app imports recognised public likes and timing settings once and keeps local media references on the Mac. Older dislikes without a recoverable recording ID stay local. A commit writes the row and its pending operation together. Each server batch takes at most 100 edits and returns up to 200 changed rows. The server uses the verified user ID, a per-owner revision, idempotency receipts and deletion markers. Clients keep newer local changes when an earlier request completes.

If the app reports unsynced changes, export the library first, reconnect and use Sync Now. Resolve each conflicting item before signing out. For a server regression, pause new logins, revoke execute on the sync RPC from authenticated callers if necessary and retain all tables and pending edits. Correct the RPC in a forward migration and restore its grant after testing. Avoid deleting the schema or removing local account directories to troubleshoot.

For a verified deletion request, privately confirm the owner and account ID, revoke sessions and delete only that Auth user through the project administrator tools. The user foreign key cascades to that owner's clock, items and receipts. Confirm the rows are gone and explain the remaining device copies and provider backup retention to the tester.
