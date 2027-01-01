package com.dasseviatechnologies.sevenfortwo

import android.app.Activity
import android.os.Bundle
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.material3.MaterialTheme
import com.amplifyframework.auth.AWSCredentials
import com.amplifyframework.auth.AWSCredentialsProvider
import com.amplifyframework.auth.AWSTemporaryCredentials
import com.amplifyframework.auth.AuthException
import com.amplifyframework.core.Consumer
import com.amplifyframework.ui.liveness.model.FaceLivenessDetectionException
import com.amplifyframework.ui.liveness.ui.FaceLivenessDetector
import com.amplifyframework.ui.liveness.ui.LivenessColorScheme

/** Only an in-process, one-use handoff. No credentials in intents or saved state. */
internal object PendingLiveness {
    class Session(
        val id: String,
        val region: String,
        val credentials: AWSTemporaryCredentials,
    )

    private var pending: Session? = null

    @Synchronized fun put(session: Session): Boolean {
        if (pending != null) return false
        pending = session
        return true
    }

    @Synchronized fun take(): Session? = pending.also { pending = null }
    @Synchronized fun clear() { pending = null }

    fun parse(value: Map<*, *>?): Session? {
        val data = value ?: return null
        val id = data["awsSessionId"] as? String ?: return null
        val region = data["region"] as? String ?: return null
        val access = data["accessKeyId"] as? String ?: return null
        val secret = data["secretAccessKey"] as? String ?: return null
        val token = data["sessionToken"] as? String ?: return null
        val expiration = (data["expirationSeconds"] as? Number)?.toLong() ?: return null
        if (!id.matches(Regex("[a-fA-F0-9]{8}(-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12}")) ||
            region != "ap-southeast-5" || access.length !in 1..256 ||
            secret.length !in 1..512 || token.length !in 1..8192 ||
            expiration <= System.currentTimeMillis() / 1000 + 20) return null
        val credentials = AWSCredentials.createAWSCredentials(access, secret, token, expiration)
            as? AWSTemporaryCredentials ?: return null
        return Session(id, region, credentials)
    }
}

/** The official SDK owns the live camera challenge; it does not confer a badge.
 * Firebase verifies the provider result and saved photo on the server. */
class LivenessActivity : ComponentActivity() {
    private var concluded = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        val session = PendingLiveness.take()
        if (session == null || savedInstanceState != null) {
            conclude(Activity.RESULT_CANCELED)
            return
        }
        val provider = object : AWSCredentialsProvider<AWSCredentials> {
            override fun fetchAWSCredentials(
                onSuccess: Consumer<AWSCredentials>,
                onError: Consumer<AuthException>,
            ) {
                onSuccess.accept(session.credentials)
            }
        }
        setContent {
            MaterialTheme(colorScheme = LivenessColorScheme.default()) {
                FaceLivenessDetector(
                    sessionId = session.id,
                    region = session.region,
                    credentialsProvider = provider,
                    onComplete = { conclude(Activity.RESULT_OK) },
                    onError = { error ->
                        conclude(if (error is FaceLivenessDetectionException.UserCancelledException)
                            Activity.RESULT_CANCELED else Activity.RESULT_FIRST_USER)
                    },
                )
            }
        }
    }

    private fun conclude(code: Int) {
        if (concluded) return
        concluded = true
        setResult(code)
        finish()
    }

    override fun onStop() {
        super.onStop()
        // Do not keep a live verification session active when backgrounded.
        if (!concluded && !isChangingConfigurations) conclude(Activity.RESULT_CANCELED)
    }
}
