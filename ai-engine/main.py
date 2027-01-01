"""AI Engine Waste Intelligence. Hanya dipanggil oleh backend, dengan kunci bersama di kepala x-engine-key."""
import asyncio
import hmac
import logging
import os
from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI, Header, HTTPException, Request
from pydantic import BaseModel, Field, model_validator

from classification.model import WasteClassifier, open_image
from prediction.forecast import forecast
from volume_estimation.volume import estimate

log = logging.getLogger('uvicorn.error')
KEY = os.getenv('AI_ENGINE_KEY', '')
MAX_BYTES = 8 * 1024 * 1024
state: dict = {'model': None}
busy = asyncio.Semaphore(1)


@asynccontextmanager
async def life(_: FastAPI):
    if len(KEY) < 24:
        raise RuntimeError('AI_ENGINE_KEY wajib diisi, minimal 24 karakter acak')
    state['model'] = WasteClassifier()
    log.info('Model %s siap', state['model'].head.version)
    yield


app = FastAPI(title='Waste Intelligence AI Engine', lifespan=life, docs_url=None, redoc_url=None, openapi_url=None)


def auth(x_engine_key: str = Header('')):
    if not hmac.compare_digest(x_engine_key.encode(), KEY.encode()):
        raise HTTPException(401, 'Kunci tidak sah')


@app.get('/')
def root():
    return {'service': 'ai-engine'}


@app.get('/health')
def health():
    m = state['model']
    return {'status': 'ok', 'ready': m is not None, 'modelVersion': m.head.version if m else None}


@app.post('/classify', dependencies=[Depends(auth)])
async def classify(request: Request):
    data = bytearray()
    async for part in request.stream():
        data += part
        if len(data) > MAX_BYTES:
            raise HTTPException(413, 'Foto terlalu besar')
    try:
        im = open_image(bytes(data))
    except ValueError as e:
        raise HTTPException(422, str(e)) from e
    except Exception as e:
        raise HTTPException(422, 'Foto tidak dapat dibaca') from e
    async with busy:  # satu per satu supaya memori server kecil tidak habis
        return await asyncio.to_thread(state['model'], im)


class Volume(BaseModel):
    category: str = Field(max_length=20)
    items: list[str | None] = Field(default=[], max_length=20)


@app.post('/volume', dependencies=[Depends(auth)])
def volume(b: Volume):
    return estimate(b.items)


class Forecast(BaseModel):
    start: str = Field(pattern=r'^\d{4}-\d{2}-\d{2}$')
    values: list[float] = Field(max_length=800)
    horizon: int = Field(7, ge=1, le=30)


@app.post('/forecast', dependencies=[Depends(auth)])
def predict(b: Forecast):
    return forecast(b.start, b.values, b.horizon)


class Vehicle(BaseModel):
    capacity: float = Field(gt=0)
    seconds: int = Field(gt=0, le=86400)
    maxStops: int | None = Field(None, ge=1)


class Problem(BaseModel):
    distance: list[list[float]] = Field(max_length=102)
    duration: list[list[float]] = Field(max_length=102)
    demands: list[float]
    priorities: list[int]
    vehicles: list[Vehicle] = Field(min_length=1, max_length=20)
    serviceSeconds: int = Field(420, ge=0, le=7200)
    endIndex: int | None = None
    timeLimit: int = Field(3, ge=1, le=10)
    allowed: list[list[int]] | None = None

    @model_validator(mode='after')
    def sizes(self):
        n = len(self.distance)
        k = n - 1 - (self.endIndex is not None)
        if n < 2 or len(self.duration) != n or any(len(r) != n for r in self.distance + self.duration) or len(self.demands) != k or len(self.priorities) != k:
            raise ValueError('Ukuran matriks tidak cocok')
        if self.endIndex is not None and self.endIndex != n - 1:
            raise ValueError('endIndex harus titik terakhir')
        if self.allowed is not None and (len(self.allowed) != k or any(v < 0 or v >= len(self.vehicles) for a in self.allowed for v in a)):
            raise ValueError('allowed tidak cocok')
        return self


@app.post('/routes/optimize', dependencies=[Depends(auth)])
def optimize(b: Problem):
    from route_optimization.solver import solve  # dimuat saat dipakai supaya memori awal kecil
    try:
        return solve(b.distance, b.duration, b.demands, b.priorities, [v.model_dump() for v in b.vehicles], b.serviceSeconds, b.endIndex, b.timeLimit, b.allowed)
    except ValueError as e:
        raise HTTPException(422, str(e)) from e
