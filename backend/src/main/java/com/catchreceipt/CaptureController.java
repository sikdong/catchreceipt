package com.catchreceipt;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.List;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

@RestController
@RequestMapping("/api/captures")
public class CaptureController {
    private final JdbcTemplate db;
    private final byte[] authorization;

    public CaptureController(JdbcTemplate db, @Value("${catchreceipt.token}") String token) {
        if (token.length() < 24) {
            throw new IllegalArgumentException("CATCHRECEIPT_TOKEN must contain at least 24 characters");
        }
        this.db = db;
        this.authorization = ("Bearer " + token).getBytes(StandardCharsets.UTF_8);
    }

    record Capture(UUID id, String memo) {}

    private void authorize(String header) {
        if (!MessageDigest.isEqual(authorization, header.getBytes(StandardCharsets.UTF_8))) {
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED);
        }
    }

    @GetMapping
    List<Capture> list(@RequestHeader(name = "Authorization", defaultValue = "") String header) {
        authorize(header);
        return db.query("SELECT id, memo FROM captures ORDER BY created_at DESC, id",
                (row, index) -> new Capture(row.getObject("id", UUID.class), row.getString("memo")));
    }

    @PostMapping(path = "/{id}", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void save(@RequestHeader(name = "Authorization", defaultValue = "") String header,
              @PathVariable UUID id, @RequestParam String memo,
              @RequestParam MultipartFile image) throws java.io.IOException {
        authorize(header);
        if (memo.length() > 1000 || !MediaType.IMAGE_JPEG_VALUE.equals(image.getContentType())) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
        }
        byte[] bytes = image.getBytes();
        if (bytes.length < 4 || bytes[0] != (byte) 0xff || bytes[1] != (byte) 0xd8
                || bytes[bytes.length - 2] != (byte) 0xff || bytes[bytes.length - 1] != (byte) 0xd9) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
        }
        db.update("""
                MERGE INTO captures AS existing
                USING (VALUES (CAST(? AS UUID), CAST(? AS VARCHAR(1000)), CAST(? AS BLOB))) AS incoming(id, memo, image)
                ON existing.id = incoming.id
                WHEN MATCHED THEN UPDATE SET memo = incoming.memo, image = incoming.image
                WHEN NOT MATCHED THEN INSERT (id, memo, image) VALUES (incoming.id, incoming.memo, incoming.image)
                """, id, memo, bytes);
    }

    @GetMapping(path = "/{id}/image", produces = MediaType.IMAGE_JPEG_VALUE)
    byte[] image(@RequestHeader(name = "Authorization", defaultValue = "") String header,
                 @PathVariable UUID id) {
        authorize(header);
        return db.query("SELECT image FROM captures WHERE id = ?",
                rows -> {
                    if (!rows.next()) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
                    return rows.getBytes(1);
                }, id);
    }

    @PatchMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void edit(@RequestHeader(name = "Authorization", defaultValue = "") String header,
              @PathVariable UUID id, @RequestBody Memo body) {
        authorize(header);
        if (body.memo() == null || body.memo().length() > 1000) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST);
        }
        if (db.update("UPDATE captures SET memo = ? WHERE id = ?", body.memo(), id) == 0) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        }
    }

    record Memo(String memo) {}
}

