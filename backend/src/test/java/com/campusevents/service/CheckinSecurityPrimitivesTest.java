package com.campusevents.service;

import com.google.zxing.BinaryBitmap;
import com.google.zxing.client.j2se.BufferedImageLuminanceSource;
import com.google.zxing.common.HybridBinarizer;
import com.google.zxing.qrcode.QRCodeReader;
import org.junit.jupiter.api.Test;

import javax.imageio.ImageIO;
import java.io.ByteArrayInputStream;
import java.util.Base64;
import java.util.HashSet;
import java.util.Set;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

class CheckinSecurityPrimitivesTest {

    private final CheckinTokenService tokenService = new CheckinTokenService();
    private final QrCodeService qrCodeService = new QrCodeService();

    @Test
    void generatedTokensAreHighEntropyBase64UrlValuesWithStableSha256Digests() {
        Set<String> tokens = new HashSet<>();
        for (int i = 0; i < 200; i++) {
            String token = tokenService.generateToken();
            assertEquals(43, token.length());
            assertTrue(token.matches("^[A-Za-z0-9_-]{43}$"));
            assertTrue(tokens.add(token));

            byte[] hash = tokenService.hashToken(token);
            assertNotNull(hash);
            assertEquals(32, hash.length);
            assertArrayEquals(hash, tokenService.hashToken(token));
        }
        assertNull(tokenService.hashToken("not-a-valid-token"));
        assertNull(tokenService.hashToken(""));
    }

    @Test
    void qrCodeImageDecodesBackToTheExactCheckinUrl() throws Exception {
        String token = tokenService.generateToken();
        String content = "http://127.0.0.1:5173/check-in#t=" + token;
        String dataUrl = qrCodeService.toPngDataUrl(content);
        assertTrue(dataUrl.startsWith("data:image/png;base64,"));

        byte[] png = Base64.getDecoder().decode(dataUrl.substring(dataUrl.indexOf(',') + 1));
        var image = ImageIO.read(new ByteArrayInputStream(png));
        var bitmap = new BinaryBitmap(new HybridBinarizer(new BufferedImageLuminanceSource(image)));
        String decoded = new QRCodeReader().decode(bitmap).getText();
        assertEquals(content, decoded);
        assertTrue(decoded.contains("/check-in#t=" + token));
        assertTrue(!decoded.matches(".*activityId.*"));
    }
}
