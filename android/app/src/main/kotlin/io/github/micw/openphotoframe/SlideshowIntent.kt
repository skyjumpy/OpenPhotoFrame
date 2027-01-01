package io.github.micw.openphotoframe

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager

/** Opens the slideshow, or brings it back if it is already there. */
object SlideshowIntent {
    fun create(context: Context): Intent =
        if (isHomeApp(context)) {
            homeIntent()
        } else {
            Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    /**
     * Whether this app is the home app of the device. Android keeps the home
     * app apart from all others: opened in any other way than with a
     * [homeIntent], there would be a second slideshow beside it.
     *
     * Only correct because the manifest lists the home intent under queries.
     * Otherwise Android 11 and newer always name this app.
     */
    fun isHomeApp(context: Context): Boolean =
        context.packageManager
            .resolveActivity(homeIntent(), PackageManager.MATCH_DEFAULT_ONLY)
            ?.activityInfo?.packageName == context.packageName

    // Must not name the app, or Android doesn't take it as the home app
    private fun homeIntent() = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
}
