# FinePost Privacy Policy

Effective December 27, 2026 · [FinePost by Photo.dll](https://github.com/CyberCat2033/FinePost)

FinePost is a desktop app for preparing, scheduling and publishing photos, videos and text. You can organize photos and write drafts without a FinePost account. The project does not operate a server to collect your drafts or credentials, sell your information or collect usage analytics. The services you choose receive data as described below.

## What stays on your device

- FinePost reads selected files and folders to create previews, group similar images and prepare exports. Local data can include file paths, hashes, image embeddings, capture information and thumbnails.
- The workspace database (`finepost.sqlite`) stores settings, account names and IDs, channel and board information, drafts, schedules, publishing history, platform IDs and available statistics. It is not encrypted as a whole.
- FinePost stores tokens, app secrets and API keys in the operating system's credential store when available. The fallback uses an encrypted file (`vault.enc`) with a separate key (`vault.key`) on the same device. Protect your user account, data directory and backups.
- The earlier Go prototype in this repository uses environment configuration, which may include a local `.env` file. The desktop credential store does not manage that file.

## When information leaves your device

**Pinterest.** You provide a Pinterest access token. FinePost uses it to check the connected account, retrieve boards and create Pins on the boards you select. If you configure token renewal, FinePost sends the refresh token and app credentials to Pinterest. FinePost caches board IDs, names and descriptions for selection and optional AI matching. A Pin can include the board ID, title, description, hashtags and selected image or video with its cover. FinePost uploads media directly to Pinterest or supplies a temporary URL for large images. It keeps returned identifiers for history, retries and requested analytics. See [Pinterest's Privacy Policy](https://policy.pinterest.com/en/privacy-policy).

**Instagram and Telegram.** FinePost sends account or channel identifiers, selected media and text to the connected platform for the actions you request. This includes scheduled posts when they become due. Connection checks and statistics requests also contact the relevant service. FinePost strips GPS data from processed photos by default. Original files sent as Telegram comments can still contain location and other metadata. Review originals before enabling that option.

**Temporary hosting.** Instagram and some Pinterest uploads require a publicly reachable media URL. Depending on your settings, FinePost uses your Cloudflare R2 bucket or a temporary Cloudflare tunnel. Anyone with a working URL may be able to retrieve the file. FinePost attempts cleanup after use. Configure a 24-hour expiration rule on your R2 bucket and check for leftover objects after interruptions.

**Optional AI.** A local model can process requests on your computer. When you select a remote provider such as OpenRouter or a custom endpoint, that provider and its model service may receive your prompt, notes, draft text, optional camera details and resized images or video frames. Hybrid mode can send a locally generated scene description to a remote text model. For Pinterest or multi-platform generation, prompts can include IDs, names and descriptions of up to 30 cached Pinterest boards, including in hybrid mode. To keep this material local, write manually or use only a local model with a local endpoint.

**Updates and downloads.** FinePost can contact GitHub to check for and download updates. You can turn off startup checks in Settings. Downloading optional model weights contacts Hugging Face. As with other network requests, the receiving services can see your IP address. Each external service applies its own privacy and retention policies.

## Removing data and disconnecting accounts

1. Cancel pending posts you no longer want to send. In **Settings → Accounts & Channels**, remove the connected account. Removing a Pinterest account clears its stored credentials and cached boards. Local drafts and publishing history can still contain references to it.
2. Revoke the app's access or invalidate its tokens at the provider. Delete published Pins or posts on the platform itself. Disconnecting FinePost does not remove them.
3. For a full local reset, clear saved credentials in Settings, quit FinePost, then remove the FinePost data and cache folders below. Check your system credential store for remaining FinePost entries. This permanently deletes the local workspace. Original media, separately exported files, backups and remote copies must be managed separately.

| System | Default data folder | Default cache folder |
| --- | --- | --- |
| Linux | `~/.local/share/finepost` | `~/.cache/finepost` |
| macOS | `~/Library/Application Support/finepost` | `~/Library/Caches/finepost` |
| Windows | `%APPDATA%\finepost` | `%LOCALAPPDATA%\finepost` |

On Linux, custom `XDG_DATA_HOME` and `XDG_CACHE_HOME` settings change the parent folders. Local data can persist until you remove it, including after uninstalling the app.

## Contact

For privacy questions or deletion guidance, [open an issue in FinePost](https://github.com/CyberCat2033/FinePost/issues/new). Issues are public. Never include tokens, personal details, private media, database files or unredacted logs.
