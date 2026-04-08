--
-- PostgreSQL database dump
--

-- Dumped from database version 15.8
-- Dumped by pg_dump version 15.8

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Required extensions (n8n migrations need uuid_generate_v4)
-- Must use explicit SCHEMA because pg_dump clears search_path above
--
CREATE EXTENSION IF NOT EXISTS "uuid-ossp" SCHEMA public;
CREATE EXTENSION IF NOT EXISTS vector SCHEMA public;

--
-- Required roles (must exist before GRANTs below)
--
DO $$
BEGIN
  IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'supabase_admin') THEN
    CREATE ROLE supabase_admin WITH LOGIN SUPERUSER PASSWORD 'supabase_admin';
  END IF;
  IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'anon') THEN
    CREATE ROLE anon NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'service_role') THEN
    CREATE ROLE service_role NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = 'authenticated') THEN
    CREATE ROLE authenticated NOLOGIN;
  END IF;
END $$;

--
-- Name: public; Type: SCHEMA; Schema: -; Owner: pg_database_owner
--

CREATE SCHEMA IF NOT EXISTS public;


ALTER SCHEMA public OWNER TO pg_database_owner;

--
-- Name: SCHEMA public; Type: COMMENT; Schema: -; Owner: pg_database_owner
--

COMMENT ON SCHEMA public IS 'standard public schema';


--
-- Name: search_memory(public.vector, double precision, integer, text); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.search_memory(query_embedding public.vector, match_threshold double precision DEFAULT 0.7, match_count integer DEFAULT 5, filter_category text DEFAULT NULL::text) RETURNS TABLE(id integer, content text, category text, importance integer, similarity double precision, metadata jsonb, created_at timestamp with time zone)
    LANGUAGE plpgsql
    AS $$
BEGIN
  RETURN QUERY
  SELECT
    ml.id,
    ml.content,
    ml.category,
    ml.importance,
    1 - (ml.embedding <=> query_embedding) as similarity,
    ml.metadata,
    ml.created_at
  FROM claw_memory_long ml
  WHERE 
    (filter_category IS NULL OR ml.category = filter_category)
    AND 1 - (ml.embedding <=> query_embedding) > match_threshold
    AND (ml.expires_at IS NULL OR ml.expires_at > now())
  ORDER BY ml.embedding <=> query_embedding
  LIMIT match_count;
END;
$$;


ALTER FUNCTION public.search_memory(query_embedding public.vector, match_threshold double precision, match_count integer, filter_category text) OWNER TO postgres;

--
-- Name: search_memory_keyword(text, integer); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.search_memory_keyword(search_query text, match_count integer DEFAULT 5) RETURNS TABLE(id integer, content text, category text, importance integer, metadata jsonb, created_at timestamp with time zone)
    LANGUAGE plpgsql
    AS $$
BEGIN
  RETURN QUERY
  SELECT
    ml.id,
    ml.content,
    ml.category,
    ml.importance,
    ml.metadata,
    ml.created_at
  FROM claw_memory_long ml
  WHERE 
    ml.content ILIKE '%' || search_query || '%'
    AND (ml.expires_at IS NULL OR ml.expires_at > now())
  ORDER BY ml.importance DESC, ml.created_at DESC
  LIMIT match_count;
END;
$$;


ALTER FUNCTION public.search_memory_keyword(search_query text, match_count integer) OWNER TO postgres;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: agents; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.claw_agents (
    id integer NOT NULL,
    key text NOT NULL,
    content text NOT NULL,
    updated_at timestamp with time zone DEFAULT now()
);


ALTER TABLE public.claw_agents OWNER TO postgres;

--
-- Name: claw_agents_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.claw_agents_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER TABLE public.claw_agents_id_seq OWNER TO postgres;

--
-- Name: claw_agents_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: postgres
--

ALTER SEQUENCE public.claw_agents_id_seq OWNED BY public.claw_agents.id;


--
-- Name: conversations; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.claw_conversations (
    id integer NOT NULL,
    session_id text NOT NULL,
    user_id text,
    role text NOT NULL,
    content text NOT NULL,
    metadata jsonb DEFAULT '{}'::jsonb,
    created_at timestamp with time zone DEFAULT now(),
    CONSTRAINT claw_conversations_role_check CHECK ((role = ANY (ARRAY['user'::text, 'assistant'::text, 'system'::text])))
);


ALTER TABLE public.claw_conversations OWNER TO postgres;

--
-- Name: claw_conversations_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.claw_conversations_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER TABLE public.claw_conversations_id_seq OWNER TO postgres;

--
-- Name: claw_conversations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: postgres
--

ALTER SEQUENCE public.claw_conversations_id_seq OWNED BY public.claw_conversations.id;


--
-- Name: heartbeat_config; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.claw_heartbeat_config (
    id integer NOT NULL,
    check_name text NOT NULL,
    config jsonb DEFAULT '{}'::jsonb NOT NULL,
    last_run timestamp with time zone,
    interval_minutes integer DEFAULT 30,
    enabled boolean DEFAULT true
);


ALTER TABLE public.claw_heartbeat_config OWNER TO postgres;

--
-- Name: claw_heartbeat_config_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.claw_heartbeat_config_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER TABLE public.claw_heartbeat_config_id_seq OWNER TO postgres;

--
-- Name: claw_heartbeat_config_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: postgres
--

ALTER SEQUENCE public.claw_heartbeat_config_id_seq OWNED BY public.claw_heartbeat_config.id;


--
-- Name: mcp_registry; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.claw_mcp_registry (
    id integer NOT NULL,
    server_name text NOT NULL,
    path text NOT NULL,
    mcp_url text NOT NULL,
    description text,
    tools text[],
    workflow_id text,
    active boolean DEFAULT true,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);


ALTER TABLE public.claw_mcp_registry OWNER TO postgres;

--
-- Name: claw_mcp_registry_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.claw_mcp_registry_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER TABLE public.claw_mcp_registry_id_seq OWNER TO postgres;

--
-- Name: claw_mcp_registry_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: postgres
--

ALTER SEQUENCE public.claw_mcp_registry_id_seq OWNED BY public.claw_mcp_registry.id;


--
-- Name: memory_daily; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.claw_memory_daily (
    id integer NOT NULL,
    date date DEFAULT CURRENT_DATE,
    content text NOT NULL,
    role text DEFAULT 'assistant'::text,
    user_id text,
    metadata jsonb DEFAULT '{}'::jsonb,
    created_at timestamp with time zone DEFAULT now()
);


ALTER TABLE public.claw_memory_daily OWNER TO postgres;

--
-- Name: claw_memory_daily_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.claw_memory_daily_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER TABLE public.claw_memory_daily_id_seq OWNER TO postgres;

--
-- Name: claw_memory_daily_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: postgres
--

ALTER SEQUENCE public.claw_memory_daily_id_seq OWNED BY public.claw_memory_daily.id;


--
-- Name: memory_long; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.claw_memory_long (
    id integer NOT NULL,
    content text NOT NULL,
    category text DEFAULT 'general'::text,
    importance integer DEFAULT 5,
    embedding public.vector(1536),
    metadata jsonb DEFAULT '{}'::jsonb,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    expires_at timestamp with time zone,
    CONSTRAINT claw_memory_long_importance_check CHECK (((importance >= 1) AND (importance <= 10)))
);


ALTER TABLE public.claw_memory_long OWNER TO postgres;

--
-- Name: claw_memory_long_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.claw_memory_long_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER TABLE public.claw_memory_long_id_seq OWNER TO postgres;

--
-- Name: claw_memory_long_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: postgres
--

ALTER SEQUENCE public.claw_memory_long_id_seq OWNED BY public.claw_memory_long.id;


--
-- Name: soul; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.claw_soul (
    id integer NOT NULL,
    key text NOT NULL,
    content text NOT NULL,
    updated_at timestamp with time zone DEFAULT now()
);


ALTER TABLE public.claw_soul OWNER TO postgres;

--
-- Name: claw_soul_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.claw_soul_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER TABLE public.claw_soul_id_seq OWNER TO postgres;

--
-- Name: claw_soul_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: postgres
--

ALTER SEQUENCE public.claw_soul_id_seq OWNED BY public.claw_soul.id;


--
-- Name: tools_config; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.claw_tools_config (
    id integer NOT NULL,
    tool_name text NOT NULL,
    config jsonb DEFAULT '{}'::jsonb NOT NULL,
    enabled boolean DEFAULT true,
    updated_at timestamp with time zone DEFAULT now()
);


ALTER TABLE public.claw_tools_config OWNER TO postgres;

--
-- Name: claw_tools_config_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.claw_tools_config_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER TABLE public.claw_tools_config_id_seq OWNER TO postgres;

--
-- Name: claw_tools_config_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: postgres
--

ALTER SEQUENCE public.claw_tools_config_id_seq OWNED BY public.claw_tools_config.id;


--
-- Name: user_profiles; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.claw_user_profiles (
    id integer NOT NULL,
    user_id text NOT NULL,
    name text,
    display_name text,
    timezone text DEFAULT 'Europe/Berlin'::text,
    preferences jsonb DEFAULT '{}'::jsonb,
    context text,
    updated_at timestamp with time zone DEFAULT now()
);


ALTER TABLE public.claw_user_profiles OWNER TO postgres;

--
-- Name: claw_user_profiles_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.claw_user_profiles_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER TABLE public.claw_user_profiles_id_seq OWNER TO postgres;

--
-- Name: claw_user_profiles_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: postgres
--

ALTER SEQUENCE public.claw_user_profiles_id_seq OWNED BY public.claw_user_profiles.id;


--
-- Name: tasks; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.claw_tasks (
    id integer NOT NULL,
    user_id text NOT NULL,
    title text NOT NULL,
    description text,
    status text DEFAULT 'pending'::text NOT NULL,
    priority text DEFAULT 'medium'::text NOT NULL,
    due_date timestamp with time zone,
    parent_id integer,
    tags text[] DEFAULT '{}'::text[],
    metadata jsonb DEFAULT '{}'::jsonb,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    completed_at timestamp with time zone,
    CONSTRAINT claw_tasks_status_check CHECK (status = ANY (ARRAY['pending'::text, 'in_progress'::text, 'done'::text, 'cancelled'::text])),
    CONSTRAINT claw_tasks_priority_check CHECK (priority = ANY (ARRAY['low'::text, 'medium'::text, 'high'::text, 'urgent'::text]))
);


ALTER TABLE public.claw_tasks OWNER TO postgres;

--
-- Name: claw_tasks_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.claw_tasks_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER TABLE public.claw_tasks_id_seq OWNER TO postgres;

--
-- Name: claw_tasks_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: postgres
--

ALTER SEQUENCE public.claw_tasks_id_seq OWNED BY public.claw_tasks.id;


--
-- Name: reminders; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.claw_reminders (
    id integer NOT NULL,
    user_id text NOT NULL,
    chat_id text NOT NULL,
    message text NOT NULL,
    remind_at timestamp with time zone NOT NULL,
    reminded_at timestamp with time zone,
    type text NOT NULL DEFAULT 'reminder',
    created_at timestamp with time zone DEFAULT now()
);

ALTER TABLE public.claw_reminders OWNER TO postgres;

CREATE SEQUENCE public.claw_reminders_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER TABLE public.claw_reminders_id_seq OWNER TO postgres;

ALTER SEQUENCE public.claw_reminders_id_seq OWNED BY public.claw_reminders.id;


--
-- Name: agents id; Type: DEFAULT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_agents ALTER COLUMN id SET DEFAULT nextval('public.claw_agents_id_seq'::regclass);


--
-- Name: conversations id; Type: DEFAULT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_conversations ALTER COLUMN id SET DEFAULT nextval('public.claw_conversations_id_seq'::regclass);


--
-- Name: heartbeat_config id; Type: DEFAULT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_heartbeat_config ALTER COLUMN id SET DEFAULT nextval('public.claw_heartbeat_config_id_seq'::regclass);


--
-- Name: mcp_registry id; Type: DEFAULT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_mcp_registry ALTER COLUMN id SET DEFAULT nextval('public.claw_mcp_registry_id_seq'::regclass);


--
-- Name: memory_daily id; Type: DEFAULT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_memory_daily ALTER COLUMN id SET DEFAULT nextval('public.claw_memory_daily_id_seq'::regclass);


--
-- Name: memory_long id; Type: DEFAULT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_memory_long ALTER COLUMN id SET DEFAULT nextval('public.claw_memory_long_id_seq'::regclass);


--
-- Name: soul id; Type: DEFAULT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_soul ALTER COLUMN id SET DEFAULT nextval('public.claw_soul_id_seq'::regclass);


--
-- Name: tools_config id; Type: DEFAULT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_tools_config ALTER COLUMN id SET DEFAULT nextval('public.claw_tools_config_id_seq'::regclass);


--
-- Name: user_profiles id; Type: DEFAULT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_user_profiles ALTER COLUMN id SET DEFAULT nextval('public.claw_user_profiles_id_seq'::regclass);


--
-- Name: tasks id; Type: DEFAULT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_tasks ALTER COLUMN id SET DEFAULT nextval('public.claw_tasks_id_seq'::regclass);


--
-- Name: reminders id; Type: DEFAULT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_reminders ALTER COLUMN id SET DEFAULT nextval('public.claw_reminders_id_seq'::regclass);


--
-- Name: agents claw_agents_key_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_agents
    ADD CONSTRAINT claw_agents_key_key UNIQUE (key);


--
-- Name: agents claw_agents_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_agents
    ADD CONSTRAINT claw_agents_pkey PRIMARY KEY (id);


--
-- Name: conversations claw_conversations_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_conversations
    ADD CONSTRAINT claw_conversations_pkey PRIMARY KEY (id);


--
-- Name: heartbeat_config claw_heartbeat_config_check_name_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_heartbeat_config
    ADD CONSTRAINT claw_heartbeat_config_check_name_key UNIQUE (check_name);


--
-- Name: heartbeat_config claw_heartbeat_config_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_heartbeat_config
    ADD CONSTRAINT claw_heartbeat_config_pkey PRIMARY KEY (id);


--
-- Name: mcp_registry claw_mcp_registry_path_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_mcp_registry
    ADD CONSTRAINT claw_mcp_registry_path_key UNIQUE (path);


--
-- Name: mcp_registry claw_mcp_registry_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_mcp_registry
    ADD CONSTRAINT claw_mcp_registry_pkey PRIMARY KEY (id);


--
-- Name: memory_daily claw_memory_daily_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_memory_daily
    ADD CONSTRAINT claw_memory_daily_pkey PRIMARY KEY (id);


--
-- Name: memory_long claw_memory_long_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_memory_long
    ADD CONSTRAINT claw_memory_long_pkey PRIMARY KEY (id);


--
-- Name: soul claw_soul_key_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_soul
    ADD CONSTRAINT claw_soul_key_key UNIQUE (key);


--
-- Name: soul claw_soul_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_soul
    ADD CONSTRAINT claw_soul_pkey PRIMARY KEY (id);


--
-- Name: tools_config claw_tools_config_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_tools_config
    ADD CONSTRAINT claw_tools_config_pkey PRIMARY KEY (id);


--
-- Name: tools_config claw_tools_config_tool_name_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_tools_config
    ADD CONSTRAINT claw_tools_config_tool_name_key UNIQUE (tool_name);


--
-- Name: user_profiles claw_user_profiles_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_user_profiles
    ADD CONSTRAINT claw_user_profiles_pkey PRIMARY KEY (id);


--
-- Name: user_profiles claw_user_profiles_user_id_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_user_profiles
    ADD CONSTRAINT claw_user_profiles_user_id_key UNIQUE (user_id);


--
-- Name: tasks claw_tasks_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_tasks
    ADD CONSTRAINT claw_tasks_pkey PRIMARY KEY (id);


--
-- Name: reminders claw_reminders_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_reminders
    ADD CONSTRAINT claw_reminders_pkey PRIMARY KEY (id);


--
-- Name: tasks claw_tasks_parent_fk; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.claw_tasks
    ADD CONSTRAINT claw_tasks_parent_fk FOREIGN KEY (parent_id) REFERENCES public.claw_tasks(id) ON DELETE CASCADE;


--
-- Name: idx_claw_tasks_user_status; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_claw_tasks_user_status ON public.claw_tasks USING btree (user_id, status);


--
-- Name: idx_claw_tasks_due_date; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_claw_tasks_due_date ON public.claw_tasks USING btree (due_date) WHERE (due_date IS NOT NULL);


--
-- Name: idx_claw_tasks_parent; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_claw_tasks_parent ON public.claw_tasks USING btree (parent_id) WHERE (parent_id IS NOT NULL);


--
-- Name: idx_claw_reminders_pending; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_claw_reminders_pending ON public.claw_reminders USING btree (remind_at) WHERE (reminded_at IS NULL);


--
-- Name: idx_claw_conversations_session; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_claw_conversations_session ON public.claw_conversations USING btree (session_id, created_at DESC);


--
-- Name: idx_claw_conversations_user; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_claw_conversations_user ON public.claw_conversations USING btree (user_id, created_at DESC);


--
-- Name: idx_claw_mcp_registry_active; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_claw_mcp_registry_active ON public.claw_mcp_registry USING btree (active);


--
-- Name: idx_claw_mcp_registry_path; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_claw_mcp_registry_path ON public.claw_mcp_registry USING btree (path);


--
-- Name: idx_claw_memory_daily_date; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_claw_memory_daily_date ON public.claw_memory_daily USING btree (date DESC);


--
-- Name: file_refs; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE IF NOT EXISTS public.claw_file_refs (
    id text NOT NULL PRIMARY KEY,
    session_id text NOT NULL,
    user_id text,
    file_name text NOT NULL,
    mime_type text DEFAULT 'application/octet-stream'::text NOT NULL,
    size_bytes integer,
    bridge_url text NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    expires_at timestamp with time zone DEFAULT (now() + '24:00:00'::interval)
);

ALTER TABLE public.claw_file_refs OWNER TO postgres;

CREATE INDEX IF NOT EXISTS idx_claw_file_refs_session ON public.claw_file_refs USING btree (session_id);
CREATE INDEX IF NOT EXISTS idx_claw_file_refs_expires ON public.claw_file_refs USING btree (expires_at);


--
-- Name: idx_claw_memory_long_category; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_claw_memory_long_category ON public.claw_memory_long USING btree (category);


--
-- Name: idx_claw_memory_long_embedding; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX IF NOT EXISTS idx_claw_memory_long_embedding ON public.claw_memory_long USING hnsw (embedding public.vector_cosine_ops);


--
-- Name: idx_claw_memory_long_importance; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_claw_memory_long_importance ON public.claw_memory_long USING btree (importance DESC);


--
-- Name: SCHEMA public; Type: ACL; Schema: -; Owner: pg_database_owner
--

GRANT USAGE ON SCHEMA public TO postgres;
GRANT USAGE ON SCHEMA public TO anon;
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT USAGE ON SCHEMA public TO service_role;


--
-- Name: FUNCTION search_memory(query_embedding public.vector, match_threshold double precision, match_count integer, filter_category text); Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON FUNCTION public.search_memory(query_embedding public.vector, match_threshold double precision, match_count integer, filter_category text) TO anon;
GRANT ALL ON FUNCTION public.search_memory(query_embedding public.vector, match_threshold double precision, match_count integer, filter_category text) TO authenticated;
GRANT ALL ON FUNCTION public.search_memory(query_embedding public.vector, match_threshold double precision, match_count integer, filter_category text) TO service_role;


--
-- Name: FUNCTION search_memory_keyword(search_query text, match_count integer); Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON FUNCTION public.search_memory_keyword(search_query text, match_count integer) TO anon;
GRANT ALL ON FUNCTION public.search_memory_keyword(search_query text, match_count integer) TO authenticated;
GRANT ALL ON FUNCTION public.search_memory_keyword(search_query text, match_count integer) TO service_role;


--
-- Name: TABLE claw_agents; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.claw_agents TO anon;
GRANT ALL ON TABLE public.claw_agents TO authenticated;
GRANT ALL ON TABLE public.claw_agents TO service_role;


--
-- Name: TABLE claw_file_refs; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.claw_file_refs TO anon;
GRANT ALL ON TABLE public.claw_file_refs TO authenticated;
GRANT ALL ON TABLE public.claw_file_refs TO service_role;


--
-- Name: SEQUENCE claw_agents_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON SEQUENCE public.claw_agents_id_seq TO anon;
GRANT ALL ON SEQUENCE public.claw_agents_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.claw_agents_id_seq TO service_role;


--
-- Name: TABLE claw_conversations; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.claw_conversations TO anon;
GRANT ALL ON TABLE public.claw_conversations TO authenticated;
GRANT ALL ON TABLE public.claw_conversations TO service_role;


--
-- Name: SEQUENCE claw_conversations_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON SEQUENCE public.claw_conversations_id_seq TO anon;
GRANT ALL ON SEQUENCE public.claw_conversations_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.claw_conversations_id_seq TO service_role;


--
-- Name: TABLE claw_heartbeat_config; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.claw_heartbeat_config TO anon;
GRANT ALL ON TABLE public.claw_heartbeat_config TO authenticated;
GRANT ALL ON TABLE public.claw_heartbeat_config TO service_role;


--
-- Name: SEQUENCE claw_heartbeat_config_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON SEQUENCE public.claw_heartbeat_config_id_seq TO anon;
GRANT ALL ON SEQUENCE public.claw_heartbeat_config_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.claw_heartbeat_config_id_seq TO service_role;


--
-- Name: TABLE claw_mcp_registry; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.claw_mcp_registry TO anon;
GRANT ALL ON TABLE public.claw_mcp_registry TO authenticated;
GRANT ALL ON TABLE public.claw_mcp_registry TO service_role;


--
-- Name: SEQUENCE claw_mcp_registry_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON SEQUENCE public.claw_mcp_registry_id_seq TO anon;
GRANT ALL ON SEQUENCE public.claw_mcp_registry_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.claw_mcp_registry_id_seq TO service_role;


--
-- Name: TABLE claw_memory_daily; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.claw_memory_daily TO anon;
GRANT ALL ON TABLE public.claw_memory_daily TO authenticated;
GRANT ALL ON TABLE public.claw_memory_daily TO service_role;


--
-- Name: SEQUENCE claw_memory_daily_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON SEQUENCE public.claw_memory_daily_id_seq TO anon;
GRANT ALL ON SEQUENCE public.claw_memory_daily_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.claw_memory_daily_id_seq TO service_role;


--
-- Name: TABLE claw_memory_long; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.claw_memory_long TO anon;
GRANT ALL ON TABLE public.claw_memory_long TO authenticated;
GRANT ALL ON TABLE public.claw_memory_long TO service_role;


--
-- Name: SEQUENCE claw_memory_long_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON SEQUENCE public.claw_memory_long_id_seq TO anon;
GRANT ALL ON SEQUENCE public.claw_memory_long_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.claw_memory_long_id_seq TO service_role;


--
-- Name: TABLE claw_soul; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.claw_soul TO anon;
GRANT ALL ON TABLE public.claw_soul TO authenticated;
GRANT ALL ON TABLE public.claw_soul TO service_role;


--
-- Name: SEQUENCE claw_soul_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON SEQUENCE public.claw_soul_id_seq TO anon;
GRANT ALL ON SEQUENCE public.claw_soul_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.claw_soul_id_seq TO service_role;


--
-- Name: TABLE claw_tools_config; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.claw_tools_config TO anon;
GRANT ALL ON TABLE public.claw_tools_config TO authenticated;
GRANT ALL ON TABLE public.claw_tools_config TO service_role;


--
-- Name: SEQUENCE claw_tools_config_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON SEQUENCE public.claw_tools_config_id_seq TO anon;
GRANT ALL ON SEQUENCE public.claw_tools_config_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.claw_tools_config_id_seq TO service_role;


--
-- Name: TABLE claw_user_profiles; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON TABLE public.claw_user_profiles TO anon;
GRANT ALL ON TABLE public.claw_user_profiles TO authenticated;
GRANT ALL ON TABLE public.claw_user_profiles TO service_role;


--
-- Name: SEQUENCE claw_user_profiles_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT ALL ON SEQUENCE public.claw_user_profiles_id_seq TO anon;
GRANT ALL ON SEQUENCE public.claw_user_profiles_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.claw_user_profiles_id_seq TO service_role;


GRANT ALL ON TABLE public.claw_tasks TO anon;
GRANT ALL ON TABLE public.claw_tasks TO authenticated;
GRANT ALL ON TABLE public.claw_tasks TO service_role;

GRANT ALL ON SEQUENCE public.claw_tasks_id_seq TO anon;
GRANT ALL ON SEQUENCE public.claw_tasks_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.claw_tasks_id_seq TO service_role;

GRANT ALL ON TABLE public.claw_reminders TO anon;
GRANT ALL ON TABLE public.claw_reminders TO authenticated;
GRANT ALL ON TABLE public.claw_reminders TO service_role;

GRANT ALL ON SEQUENCE public.claw_reminders_id_seq TO anon;
GRANT ALL ON SEQUENCE public.claw_reminders_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.claw_reminders_id_seq TO service_role;

--
-- Name: projects; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE IF NOT EXISTS public.claw_projects (
    id integer NOT NULL,
    name text NOT NULL,
    status text DEFAULT 'active'::text NOT NULL,
    content text DEFAULT ''::text NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    CONSTRAINT claw_projects_status_check CHECK ((status = ANY (ARRAY['active'::text, 'paused'::text, 'completed'::text])))
);

ALTER TABLE public.claw_projects OWNER TO postgres;

CREATE SEQUENCE IF NOT EXISTS public.claw_projects_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER TABLE public.claw_projects_id_seq OWNER TO postgres;

ALTER SEQUENCE public.claw_projects_id_seq OWNED BY public.claw_projects.id;

ALTER TABLE ONLY public.claw_projects ALTER COLUMN id SET DEFAULT nextval('public.claw_projects_id_seq'::regclass);

-- Use DO block for idempotent constraint creation
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'claw_projects_pkey') THEN
    ALTER TABLE ONLY public.claw_projects ADD CONSTRAINT claw_projects_pkey PRIMARY KEY (id);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'claw_projects_name_key') THEN
    ALTER TABLE ONLY public.claw_projects ADD CONSTRAINT claw_projects_name_key UNIQUE (name);
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_claw_projects_status ON public.claw_projects USING btree (status);
CREATE INDEX IF NOT EXISTS idx_claw_projects_updated ON public.claw_projects USING btree (updated_at DESC);

GRANT ALL ON TABLE public.claw_projects TO anon;
GRANT ALL ON TABLE public.claw_projects TO authenticated;
GRANT ALL ON TABLE public.claw_projects TO service_role;

GRANT ALL ON SEQUENCE public.claw_projects_id_seq TO anon;
GRANT ALL ON SEQUENCE public.claw_projects_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.claw_projects_id_seq TO service_role;


-- Migration: add type column to reminders (idempotent for updates)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'reminders' AND column_name = 'type'
  ) THEN
    ALTER TABLE public.claw_reminders ADD COLUMN type text NOT NULL DEFAULT 'reminder';
  END IF;
END $$;


--
-- Name: scheduled_actions; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE IF NOT EXISTS public.claw_scheduled_actions (
    id integer NOT NULL,
    user_id text NOT NULL,
    chat_id text NOT NULL,
    name text NOT NULL,
    action_type text NOT NULL DEFAULT 'agent_task',
    instruction text NOT NULL,
    schedule jsonb NOT NULL,
    timezone text DEFAULT 'Europe/Berlin',
    enabled boolean DEFAULT true,
    last_run timestamp with time zone,
    next_run timestamp with time zone,
    run_count integer DEFAULT 0,
    max_runs integer,
    notify_mode text NOT NULL DEFAULT 'always',
    metadata jsonb DEFAULT '{}'::jsonb,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);

ALTER TABLE public.claw_scheduled_actions OWNER TO postgres;

CREATE SEQUENCE IF NOT EXISTS public.claw_scheduled_actions_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;

ALTER TABLE public.claw_scheduled_actions_id_seq OWNER TO postgres;

ALTER SEQUENCE public.claw_scheduled_actions_id_seq OWNED BY public.claw_scheduled_actions.id;

ALTER TABLE ONLY public.claw_scheduled_actions ALTER COLUMN id SET DEFAULT nextval('public.claw_scheduled_actions_id_seq'::regclass);

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'claw_scheduled_actions_pkey') THEN
    ALTER TABLE ONLY public.claw_scheduled_actions ADD CONSTRAINT claw_scheduled_actions_pkey PRIMARY KEY (id);
  END IF;
END $$;

-- Add notify_mode column for existing installations (CREATE TABLE IF NOT EXISTS skips new columns)
ALTER TABLE public.claw_scheduled_actions ADD COLUMN IF NOT EXISTS notify_mode TEXT NOT NULL DEFAULT 'always';

CREATE INDEX IF NOT EXISTS idx_claw_scheduled_actions_due ON public.claw_scheduled_actions (next_run) WHERE enabled = true;
CREATE INDEX IF NOT EXISTS idx_claw_scheduled_actions_user ON public.claw_scheduled_actions (user_id);

GRANT ALL ON TABLE public.claw_scheduled_actions TO anon;
GRANT ALL ON TABLE public.claw_scheduled_actions TO authenticated;
GRANT ALL ON TABLE public.claw_scheduled_actions TO service_role;

GRANT ALL ON SEQUENCE public.claw_scheduled_actions_id_seq TO anon;
GRANT ALL ON SEQUENCE public.claw_scheduled_actions_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.claw_scheduled_actions_id_seq TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: public; Owner: postgres
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES  TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES  TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES  TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES  TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: public; Owner: supabase_admin
--

ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON SEQUENCES  TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON SEQUENCES  TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON SEQUENCES  TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON SEQUENCES  TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR FUNCTIONS; Type: DEFAULT ACL; Schema: public; Owner: postgres
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS  TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS  TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS  TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS  TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR FUNCTIONS; Type: DEFAULT ACL; Schema: public; Owner: supabase_admin
--

ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON FUNCTIONS  TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON FUNCTIONS  TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON FUNCTIONS  TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON FUNCTIONS  TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: public; Owner: postgres
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES  TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES  TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES  TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES  TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: public; Owner: supabase_admin
--

ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON TABLES  TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON TABLES  TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON TABLES  TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON TABLES  TO service_role;


--
-- PostgreSQL database dump complete
--


-- Setup wizard fields (added after initial schema)
ALTER TABLE public.claw_user_profiles
  ADD COLUMN IF NOT EXISTS setup_done boolean DEFAULT false,
  ADD COLUMN IF NOT EXISTS setup_step integer DEFAULT 0;

-- Template Registry columns (Phase 1: Library Manager)
ALTER TABLE public.claw_mcp_registry
  ADD COLUMN IF NOT EXISTS template_id text,
  ADD COLUMN IF NOT EXISTS template_type text DEFAULT 'custom',
  ADD COLUMN IF NOT EXISTS sub_workflow_id text;

-- Phase 2: Credential Flow (One-Time-Link)
CREATE TABLE IF NOT EXISTS public.claw_credential_tokens (
  token       UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  template_id TEXT NOT NULL,
  cred_key    TEXT NOT NULL,
  cred_label  TEXT,
  cred_hint   TEXT,
  expires_at  TIMESTAMPTZ NOT NULL DEFAULT NOW() + INTERVAL '10 minutes',
  used        BOOLEAN DEFAULT false,
  created_at  TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.claw_template_credentials (
  id          SERIAL PRIMARY KEY,
  template_id TEXT NOT NULL,
  cred_key    TEXT NOT NULL,
  cred_value  TEXT NOT NULL,
  created_at  TIMESTAMPTZ DEFAULT NOW(),
  updated_at  TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(template_id, cred_key)
);

CREATE INDEX IF NOT EXISTS idx_claw_credential_tokens_expires
  ON public.claw_credential_tokens (expires_at) WHERE used = false;
CREATE INDEX IF NOT EXISTS idx_claw_template_credentials_template
  ON public.claw_template_credentials (template_id);

-- Roles already created at top of file (before GRANTs)
GRANT ALL ON SCHEMA public TO supabase_admin;
GRANT ALL ON ALL TABLES IN SCHEMA public TO supabase_admin;
GRANT USAGE ON SCHEMA public TO anon, service_role;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO anon;
GRANT ALL ON ALL TABLES IN SCHEMA public TO service_role;
GRANT ALL ON SEQUENCE public.claw_template_credentials_id_seq TO anon, authenticated, service_role;


-- =============================================================================
-- Multi-Tenant / Multi-Agent Architecture
-- =============================================================================

-- -----------------------------------------------------------------------------
-- tenants
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.claw_tenants (
    id          SERIAL PRIMARY KEY,
    name        TEXT NOT NULL,
    slug        TEXT NOT NULL UNIQUE,
    settings    JSONB DEFAULT '{}',
    active      BOOLEAN DEFAULT true,
    created_at  TIMESTAMPTZ DEFAULT now()
);

GRANT ALL ON TABLE    public.claw_tenants TO anon, authenticated, service_role;
GRANT ALL ON SEQUENCE public.claw_tenants_id_seq TO anon, authenticated, service_role;

-- -----------------------------------------------------------------------------
-- agent_definitions  (replaces global soul + agents tables)
-- tenant_id + slug must be unique; user_id NULL = tenant-level (shared)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.claw_agent_definitions (
    id          SERIAL PRIMARY KEY,
    tenant_id   INTEGER REFERENCES public.claw_tenants(id) ON DELETE CASCADE,
    user_id     TEXT,
    name        TEXT NOT NULL,
    slug        TEXT NOT NULL,
    soul        TEXT NOT NULL DEFAULT '',
    config      JSONB DEFAULT '{}',
    is_default  BOOLEAN DEFAULT false,
    created_at  TIMESTAMPTZ DEFAULT now(),
    updated_at  TIMESTAMPTZ DEFAULT now(),
    UNIQUE (tenant_id, slug)
);

CREATE INDEX IF NOT EXISTS idx_claw_agent_definitions_tenant
    ON public.claw_agent_definitions (tenant_id);
CREATE INDEX IF NOT EXISTS idx_claw_agent_definitions_default
    ON public.claw_agent_definitions (tenant_id, is_default) WHERE is_default = true;

GRANT ALL ON TABLE    public.claw_agent_definitions TO anon, authenticated, service_role;
GRANT ALL ON SEQUENCE public.claw_agent_definitions_id_seq TO anon, authenticated, service_role;

-- -----------------------------------------------------------------------------
-- agent_instances  (user ↔ agent_definition binding + per-instance overrides)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.claw_agent_instances (
    id                  SERIAL PRIMARY KEY,
    user_id             TEXT NOT NULL,
    tenant_id           INTEGER REFERENCES public.claw_tenants(id) ON DELETE CASCADE,
    agent_definition_id INTEGER REFERENCES public.claw_agent_definitions(id),
    overrides           JSONB DEFAULT '{}',
    active              BOOLEAN DEFAULT true,
    created_at          TIMESTAMPTZ DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_claw_agent_instances_user
    ON public.claw_agent_instances (user_id, active);
CREATE INDEX IF NOT EXISTS idx_claw_agent_instances_tenant
    ON public.claw_agent_instances (tenant_id);

GRANT ALL ON TABLE    public.claw_agent_instances TO anon, authenticated, service_role;
GRANT ALL ON SEQUENCE public.claw_agent_instances_id_seq TO anon, authenticated, service_role;

-- -----------------------------------------------------------------------------
-- Extend existing tables
-- -----------------------------------------------------------------------------

-- user_profiles: link to tenant
ALTER TABLE public.claw_user_profiles
    ADD COLUMN IF NOT EXISTS tenant_id INTEGER REFERENCES public.claw_tenants(id);

-- memory_long: was missing user_id — memories were shared across all users
ALTER TABLE public.claw_memory_long
    ADD COLUMN IF NOT EXISTS user_id TEXT,
    ADD COLUMN IF NOT EXISTS agent_instance_id INTEGER REFERENCES public.claw_agent_instances(id);

CREATE INDEX IF NOT EXISTS idx_claw_memory_long_user
    ON public.claw_memory_long (user_id);

-- conversations: link to agent_instance
ALTER TABLE public.claw_conversations
    ADD COLUMN IF NOT EXISTS agent_instance_id INTEGER REFERENCES public.claw_agent_instances(id);

-- mcp_registry: skills scoped per tenant (NULL = globally available)
ALTER TABLE public.claw_mcp_registry
    ADD COLUMN IF NOT EXISTS tenant_id INTEGER REFERENCES public.claw_tenants(id);

-- tools_config: three-level resolution (global → tenant → instance)
-- tenant/instance opt-in via enabled flag; config is deep-merged across levels
ALTER TABLE public.claw_tools_config
    ADD COLUMN IF NOT EXISTS tenant_id INTEGER REFERENCES public.claw_tenants(id),
    ADD COLUMN IF NOT EXISTS agent_instance_id INTEGER REFERENCES public.claw_agent_instances(id);

CREATE INDEX IF NOT EXISTS idx_claw_tools_config_tenant
    ON public.claw_tools_config (tenant_id) WHERE tenant_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_claw_tools_config_instance
    ON public.claw_tools_config (agent_instance_id) WHERE agent_instance_id IS NOT NULL;

-- projects: was missing user_id and tenant scope
ALTER TABLE public.claw_projects
    ADD COLUMN IF NOT EXISTS user_id TEXT,
    ADD COLUMN IF NOT EXISTS tenant_id INTEGER REFERENCES public.claw_tenants(id);

-- -----------------------------------------------------------------------------
-- Migration: backfill existing data into default tenant
-- Safe to run multiple times (idempotent via WHERE conditions)
-- -----------------------------------------------------------------------------
DO $$
DECLARE
    v_tenant_id  INTEGER;
    v_def_id     INTEGER;
    v_soul       TEXT;
    v_config     JSONB;
    v_first_user TEXT;
BEGIN
    -- 1. Create default tenant if none exists
    IF NOT EXISTS (SELECT 1 FROM public.claw_tenants LIMIT 1) THEN
        INSERT INTO public.claw_tenants (name, slug)
        VALUES ('Default', 'default')
        RETURNING id INTO v_tenant_id;
    ELSE
        SELECT id INTO v_tenant_id FROM public.claw_tenants ORDER BY id ASC LIMIT 1;
    END IF;

    -- 2. Assign all unscoped users to the default tenant
    UPDATE public.claw_user_profiles
    SET tenant_id = v_tenant_id
    WHERE tenant_id IS NULL;

    -- 3. Build default agent_definition from existing soul + agents rows
    IF NOT EXISTS (
        SELECT 1 FROM public.claw_agent_definitions WHERE tenant_id = v_tenant_id AND is_default = true
    ) THEN
        SELECT content INTO v_soul FROM public.claw_soul WHERE key = 'personality' LIMIT 1;
        SELECT jsonb_object_agg(key, content) INTO v_config FROM public.claw_agents;

        INSERT INTO public.claw_agent_definitions (tenant_id, name, slug, soul, config, is_default)
        VALUES (
            v_tenant_id,
            'Default Agent',
            'default',
            COALESCE(v_soul, ''),
            COALESCE(v_config, '{}'),
            true
        )
        RETURNING id INTO v_def_id;

        -- 4. Create an agent_instance for every existing user
        INSERT INTO public.claw_agent_instances (user_id, tenant_id, agent_definition_id, active)
        SELECT up.user_id, v_tenant_id, v_def_id, true
        FROM public.claw_user_profiles up
        WHERE NOT EXISTS (
            SELECT 1 FROM public.claw_agent_instances ai WHERE ai.user_id = up.user_id
        );
    END IF;

    -- 5. Backfill memory_long: assign orphan rows to the first user
    SELECT user_id INTO v_first_user FROM public.claw_user_profiles ORDER BY id ASC LIMIT 1;
    IF v_first_user IS NOT NULL THEN
        UPDATE public.claw_memory_long
        SET user_id = v_first_user
        WHERE user_id IS NULL;
    END IF;
END $$;
