"""FastAPI application entry point.

Run (development):  .venv\\Scripts\\uvicorn app.main:app --reload
Interactive docs:   http://localhost:8000/docs
"""

import logging

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api.routes import admin, auth, dashboards, faculty_student, health
from app.core.config import get_settings
from app.core.errors import register_error_handlers
from app.core.rate_limit import limiter

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")


def create_app() -> FastAPI:
    settings = get_settings()
    is_prod = settings.environment == "production"
    app = FastAPI(
        title="Smart Attendance API",
        version="0.4.0",
        description="Backend for the Smart Attendance Management System.",
        docs_url=None if is_prod else "/docs",
        redoc_url=None if is_prod else "/redoc",
        openapi_url=None if is_prod else "/openapi.json",
    )
    app.state.limiter = limiter
    register_error_handlers(app)

    if settings.cors_origins:
        app.add_middleware(
            CORSMiddleware,
            allow_origins=settings.cors_origins,
            allow_credentials=False,
            allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE"],
            allow_headers=["Authorization", "Content-Type"],
        )

    app.include_router(health.router, prefix="/api")
    app.include_router(auth.router, prefix="/api")
    app.include_router(dashboards.router, prefix="/api")
    app.include_router(admin.router, prefix="/api")
    app.include_router(faculty_student.router, prefix="/api")
    return app


app = create_app()
