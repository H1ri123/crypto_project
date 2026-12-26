import base64
import binascii
import os

from fastapi import APIRouter
from fastapi.responses import JSONResponse

router = APIRouter()


@router.get("/secret")
async def decode_secret() -> JSONResponse:
    """Decode ENCODED_TEXT using Base64 followed by repeating-key XOR with SECRET_KEY."""
    encoded_text = os.getenv("ENCODED_TEXT")
    secret_key = os.getenv("SECRET_KEY")

    if not encoded_text or not encoded_text.strip() or not secret_key:
        return JSONResponse(
            status_code=400,
            content={
                "error": "Missing ENCODED_TEXT or SECRET_KEY environment variable."
            },
        )

    try:
        encrypted_bytes = base64.b64decode(encoded_text.strip(), validate=True)
        key_bytes = secret_key.encode("utf-8")
        decrypted_bytes = bytes(
            byte ^ key_bytes[i % len(key_bytes)]
            for i, byte in enumerate(encrypted_bytes)
        )
        decoded_utf8_text = decrypted_bytes.decode("utf-8")
    except (binascii.Error, ValueError):
        return JSONResponse(
            status_code=400,
            content={"error": "ENCODED_TEXT is not valid Base64."},
        )
    except UnicodeDecodeError:
        return JSONResponse(
            status_code=400,
            content={"error": "Decoded bytes are not valid UTF-8 text."},
        )

    return JSONResponse(status_code=200, content={"feature": decoded_utf8_text})
