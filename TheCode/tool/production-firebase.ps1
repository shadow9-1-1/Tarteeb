# Both Android commands use the same live project and public client settings.
function Get-TarteebProductionConfig {
    $path = 'config/production.firebase.local.json'
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing required file $path" }
    $config = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
    $sender = $config.FIREBASE_MESSAGING_SENDER_ID
    if ($config.APP_ENV -cne 'production' -or $config.FIREBASE_MODE -cne 'live' -or
        $config.FIREBASE_PROJECT_ID -cne 'tarteeb-402-prod' -or
        $config.FIREBASE_ANDROID_PACKAGE_NAME -cne 'com.tarteeb.tarteeb' -or
        $sender -notmatch '^\d+$' -or
        $config.FIREBASE_APP_ID -cnotmatch ('^1:' + $sender + ':android:[a-fA-F0-9]+$') -or
        $config.FIREBASE_API_KEY -cnotmatch '^AIza[\w-]{35}$') {
        throw 'Expected live Firebase settings for the Tarteeb production Android app.'
    }
    return $path
}
