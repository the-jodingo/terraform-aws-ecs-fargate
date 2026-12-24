"""HTTP API around the RAG pipeline: expand the question, retrieve, rerank, answer."""

import os
from contextlib import asynccontextmanager

from fastapi import FastAPI, HTTPException, Request
from openai import OpenAIError
from pydantic import BaseModel, Field

from answer_chain import build_answer_chain, format_context
from ingest import embed_and_store, load_documents, split_documents
from query_expansion import RERANK_TOP_N, retrieve_with_expansion
from reranker import get_reranker_model, rerank
from retriever import build_retriever

DOCUMENTS_DIR = os.getenv("DOCUMENTS_DIR", "docs")


@asynccontextmanager
async def lifespan(app: FastAPI):
    # shortcut: every task embeds the PDFs into memory at startup, move to a shared
    # vector store when the document set takes more than a few seconds to embed.
    chunks = split_documents(load_documents(DOCUMENTS_DIR))
    app.state.retriever = build_retriever(embed_and_store(chunks))
    app.state.answer_chain = build_answer_chain()
    get_reranker_model()
    yield


app = FastAPI(title="RAG API", lifespan=lifespan)


class Question(BaseModel):
    question: str = Field(min_length=3, max_length=500)


class Source(BaseModel):
    file: str
    page: int


class Answer(BaseModel):
    answer: str
    sources: list[Source]


@app.get("/health")
def health() -> dict:
    # Does not call OpenAI, so an OpenAI outage does not make ECS replace healthy tasks.
    return {"status": "ok"}


@app.post("/ask")
def ask(body: Question, request: Request) -> Answer:
    state = request.app.state
    try:
        candidates = retrieve_with_expansion(body.question, state.retriever)
        chunks = rerank(body.question, candidates, top_n=RERANK_TOP_N, show_comparison=False)
        answer = state.answer_chain.invoke(
            {"context": format_context(chunks), "question": body.question}
        )
    except OpenAIError as exc:
        raise HTTPException(502, "The model provider did not answer") from exc

    sources = [
        Source(file=os.path.basename(c.metadata["source"]), page=c.metadata["page"] + 1)
        for c in chunks
    ]
    return Answer(answer=answer, sources=sources)
