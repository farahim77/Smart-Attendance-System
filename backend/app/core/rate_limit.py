from slowapi import Limiter
from slowapi.util import get_remote_address

from app.core.config import get_settings

# In-memory storage: fine for a single server process. With several
# workers/servers, switch storage_uri to Redis so limits are shared.
limiter = Limiter(
    key_func=get_remote_address,
    enabled=get_settings().rate_limit_enabled,
)
