import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyStore;
import java.security.PrivateKey;
import java.security.Signature;

class ManifestSignature {
    public static void main(String[] args) throws Exception {
        var storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD").toCharArray();
        var keyPassword = System.getenv("ANDROID_KEY_PASSWORD").toCharArray();
        var keyStore = KeyStore.getInstance("PKCS12");
        try (var input = Files.newInputStream(Path.of(args[0]))) {
            keyStore.load(input, storePassword);
        }
        var key = (PrivateKey) keyStore.getKey(System.getenv("ANDROID_KEY_ALIAS"), keyPassword);
        var signer = Signature.getInstance("SHA256withRSA");
        signer.initSign(key);
        signer.update(Files.readAllBytes(Path.of(args[1])));
        Files.write(Path.of(args[2]), signer.sign());
    }
}
