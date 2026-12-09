def main [data_dir: string, password_file: string] {
    let settings_db = ($data_dir | path join "settings.db")
    let password = (open --raw $password_file | str trim)
    let account_json = ({active: true, resource: "hex", savepass: true, password: $password} | to json)

    if not ($settings_db | path exists) {
        stor open | query db "CREATE TABLE settings (name TEXT UNIQUE, settings TEXT)"
        stor open | query db "CREATE TABLE account_settings (account TEXT UNIQUE, settings TEXT)"
        for name in [app soundevents proxies plugins workspaces window_sizes] {
            stor open | query db "INSERT INTO settings(name, settings) VALUES (?, ?)" --params [$name "{}"]
        }
        stor open | query db "INSERT INTO account_settings(account, settings) VALUES (?, ?)" --params ["weegs@disroot.org" $account_json]
        stor export --file-name $settings_db
    } else {
        let exists = (
            try {
                open $settings_db | query db "SELECT COUNT(*) AS cnt FROM account_settings WHERE account = ?" --params ["weegs@disroot.org"] | get cnt.0
            } catch {
                0
            }
        )
        if $exists == 0 {
            open $settings_db | query db "INSERT INTO account_settings(account, settings) VALUES (?, ?)" --params ["weegs@disroot.org" $account_json]
        }
    }
}
