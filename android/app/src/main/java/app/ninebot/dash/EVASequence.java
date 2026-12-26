package app.ninebot.dash;

import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.Base64;

final class EVASequence {
    private static final byte[] PREFIX_DOMAIN =
        "NinebotDashX/Android/direction-pad/".getBytes(StandardCharsets.US_ASCII);
    private static final String[] PREFIX_DIGESTS = {
        "YscnCdrtJskUF9YuuYWz0PueOY/+uUr4KA5R5YuZ4JQ=",
        "1lrcPgyrZii/Ulqii9AFXsEHP0e0dyrbwMVA9sJ8GNc=",
        "1hp8GYjkqdH02PhbUoXcDV9NCCql6Lv5xD5JKRKR+9I=",
        "Tk+wdfU12KW5acQr8mw823xSZGg07LUUzFSLhedO6+4=",
        "hvcoJMOIKomhwgv5lYfiungfTIrtN6GcH0uNNQy/esg=",
        "9AUPjGGw0MxwKYGoSqWMHt0V1kuiu/n8aOkDz/T4c+A=",
        "Hi6dxfdOPE4PrEdiKoDZk2vyXsLwYNI0CUijO48b4jk=",
        "wTzogwpRlY5VD1wFyYGvGdmTBll216N3C8tqCD5oJEE=",
        "Dd/mWWrJaKDtrDd02MX+0uclicvRmhtS6shx6diqOxA="
    };
    private final int[] input = new int[PREFIX_DIGESTS.length];
    private final ByteBuffer bytes = ByteBuffer.allocate(Integer.BYTES * input.length);
    private final MessageDigest digest = sha256();
    private int length;

    int count() { return length; }
    void reset() { length = 0; }

    boolean append(int key) {
        input[length++] = key;
        while (!matchesPrefix()) {
            System.arraycopy(input, 1, input, 0, --length);
        }
        if (length != input.length) return false;
        reset();
        return true;
    }

    private boolean matchesPrefix() {
        if (length == 0) return true;
        bytes.clear();
        for (int index = 0; index < length; index++) bytes.putInt(input[index]);
        digest.reset();
        digest.update(PREFIX_DOMAIN);
        digest.update(bytes.array(), 0, bytes.position());
        String prefix = Base64.getEncoder().encodeToString(digest.digest());
        return PREFIX_DIGESTS[length - 1].equals(prefix);
    }

    private static MessageDigest sha256() {
        try {
            return MessageDigest.getInstance("SHA-256");
        } catch (NoSuchAlgorithmException error) {
            throw new AssertionError(error);
        }
    }
}
