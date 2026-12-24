"""API tests with the OpenAI and reranker calls faked, so they need no key or network."""

import pytest
from fastapi.testclient import TestClient
from langchain_core.documents import Document
from openai import OpenAIError

import main

CHUNK = Document("Q2 revenue was 10M", metadata={"source": "docs/q2.pdf", "page": 1})


class FakeChain:
    error = None

    def invoke(self, inputs):
        if self.error:
            raise self.error
        assert "Q2 revenue was 10M" in inputs["context"]
        return "10M"


@pytest.fixture
def chain():
    return FakeChain()


@pytest.fixture
def client(monkeypatch, chain):
    # load_documents and split_documents stay real, so the bundled PDFs are parsed too.
    monkeypatch.setattr(main, "embed_and_store", lambda chunks: chunks)
    monkeypatch.setattr(main, "build_retriever", lambda store: store)
    monkeypatch.setattr(main, "build_answer_chain", lambda: chain)
    monkeypatch.setattr(main, "get_reranker_model", lambda: None)
    monkeypatch.setattr(main, "retrieve_with_expansion", lambda q, r: [CHUNK])
    monkeypatch.setattr(main, "rerank", lambda q, chunks, **kw: chunks)
    with TestClient(main.app) as c:
        yield c


def test_health(client):
    assert client.get("/health").json() == {"status": "ok"}


def test_startup_indexes_the_bundled_reports(client):
    files = {c.metadata["source"] for c in main.app.state.retriever}
    assert len(files) == 3


def test_ask_returns_answer_and_one_based_page(client):
    r = client.post("/ask", json={"question": "What was Q2 revenue?"})
    assert r.status_code == 200
    assert r.json() == {"answer": "10M", "sources": [{"file": "q2.pdf", "page": 2}]}


@pytest.mark.parametrize("question", ["", "x" * 501])
def test_ask_rejects_bad_length(client, question):
    assert client.post("/ask", json={"question": question}).status_code == 422


def test_ask_maps_provider_failure_to_502(client, chain):
    chain.error = OpenAIError("secret detail")
    r = client.post("/ask", json={"question": "What was Q2 revenue?"})
    assert r.status_code == 502
    assert "secret detail" not in r.text
