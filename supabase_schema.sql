-- ====================================================================
-- Smart Library: Supabase Database Schema
-- Run this script in your Supabase Dashboard -> SQL Editor
-- Project URL: https://jcxdjajtipyigyaepsiz.supabase.co
-- ====================================================================

-- 1. Create the 'books' table
CREATE TABLE IF NOT EXISTS public.books (
    id BIGSERIAL PRIMARY KEY,
    title TEXT NOT NULL,
    author TEXT NOT NULL,
    isbn TEXT,
    publisher TEXT,
    category TEXT,
    publication_year TEXT,
    total_copies INTEGER NOT NULL DEFAULT 1,
    available_copies INTEGER NOT NULL DEFAULT 1,
    circulation INTEGER NOT NULL DEFAULT 0,
    shelf_number TEXT NOT NULL,
    cover_image_url TEXT,
    description TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2. Create index on ISBN for fast duplicate checking and lookups
CREATE INDEX IF NOT EXISTS idx_books_isbn ON public.books (isbn);
CREATE INDEX IF NOT EXISTS idx_books_category ON public.books (category);

-- 3. Enable Row Level Security (RLS)
ALTER TABLE public.books ENABLE ROW LEVEL SECURITY;

-- 4. Set RLS Policies for books table (Full access for app operations)
DROP POLICY IF EXISTS "Allow public read access on books" ON public.books;
CREATE POLICY "Allow public read access on books" ON public.books
    FOR SELECT USING (true);

DROP POLICY IF EXISTS "Allow public insert access on books" ON public.books;
CREATE POLICY "Allow public insert access on books" ON public.books
    FOR INSERT WITH CHECK (true);

DROP POLICY IF EXISTS "Allow public update access on books" ON public.books;
CREATE POLICY "Allow public update access on books" ON public.books
    FOR UPDATE USING (true);

DROP POLICY IF EXISTS "Allow public delete access on books" ON public.books;
CREATE POLICY "Allow public delete access on books" ON public.books
    FOR DELETE USING (true);

-- 5. Grant table and sequence permissions to anon, authenticated, and service_role
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT ALL ON TABLE public.books TO anon, authenticated, service_role;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO anon, authenticated, service_role;

-- 6. Set Storage RLS Policies for 'book-covers' bucket
-- Allows public uploads and reading of book cover images
INSERT INTO storage.buckets (id, name, public)
VALUES ('book-covers', 'book-covers', true)
ON CONFLICT (id) DO UPDATE SET public = true;

DROP POLICY IF EXISTS "Allow public upload to book-covers" ON storage.objects;
CREATE POLICY "Allow public upload to book-covers" ON storage.objects
    FOR INSERT WITH CHECK (bucket_id = 'book-covers');

DROP POLICY IF EXISTS "Allow public read from book-covers" ON storage.objects;
CREATE POLICY "Allow public read from book-covers" ON storage.objects
    FOR SELECT USING (bucket_id = 'book-covers');

-- 7. Create / update 'members' table for Member Profile & Admin Members
CREATE TABLE IF NOT EXISTS public.members (
    id BIGSERIAL PRIMARY KEY,
    firebase_uid TEXT,
    full_name TEXT NOT NULL DEFAULT 'Member',
    email TEXT,
    student_id TEXT,
    department TEXT,
    phone TEXT,
    address TEXT,
    photo_base64 TEXT,
    books_read INTEGER NOT NULL DEFAULT 0,
    borrowed_now INTEGER NOT NULL DEFAULT 0,
    monthly_goal INTEGER NOT NULL DEFAULT 5,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.members ADD COLUMN IF NOT EXISTS firebase_uid TEXT;
ALTER TABLE public.members ADD COLUMN IF NOT EXISTS full_name TEXT;
ALTER TABLE public.members ADD COLUMN IF NOT EXISTS email TEXT;
ALTER TABLE public.members ADD COLUMN IF NOT EXISTS student_id TEXT;
ALTER TABLE public.members ADD COLUMN IF NOT EXISTS department TEXT;
ALTER TABLE public.members ADD COLUMN IF NOT EXISTS institution TEXT;
ALTER TABLE public.members ADD COLUMN IF NOT EXISTS phone TEXT;
ALTER TABLE public.members ADD COLUMN IF NOT EXISTS address TEXT;
ALTER TABLE public.members ADD COLUMN IF NOT EXISTS photo_base64 TEXT;
ALTER TABLE public.members ADD COLUMN IF NOT EXISTS books_read INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.members ADD COLUMN IF NOT EXISTS borrowed_now INTEGER NOT NULL DEFAULT 0;
ALTER TABLE public.members ADD COLUMN IF NOT EXISTS monthly_goal INTEGER NOT NULL DEFAULT 5;
ALTER TABLE public.members ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT true;

ALTER TABLE public.members ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow public read access on members" ON public.members;
CREATE POLICY "Allow public read access on members" ON public.members
    FOR SELECT USING (true);

DROP POLICY IF EXISTS "Allow public insert access on members" ON public.members;
CREATE POLICY "Allow public insert access on members" ON public.members
    FOR INSERT WITH CHECK (true);

DROP POLICY IF EXISTS "Allow public update access on members" ON public.members;
CREATE POLICY "Allow public update access on members" ON public.members
    FOR UPDATE USING (true);

DROP POLICY IF EXISTS "Allow public delete access on members" ON public.members;
CREATE POLICY "Allow public delete access on members" ON public.members
    FOR DELETE USING (true);

GRANT ALL ON TABLE public.members TO anon, authenticated, service_role;

-- 8. Create 'notifications', 'requests', and 'borrow_records' tables for Member Alerts & Loans
CREATE TABLE IF NOT EXISTS public.notifications (
    id BIGSERIAL PRIMARY KEY,
    member_id BIGINT,
    firebase_uid TEXT,
    email TEXT,
    student_id TEXT,
    target TEXT DEFAULT 'member',
    type TEXT NOT NULL DEFAULT 'general',
    title TEXT NOT NULL,
    message TEXT NOT NULL,
    book_title TEXT,
    due_date TIMESTAMPTZ,
    is_read BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.requests (
    id BIGSERIAL PRIMARY KEY,
    member_id BIGINT,
    firebase_uid TEXT,
    email TEXT,
    student_id TEXT,
    book_id BIGINT,
    book_title TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'pending',
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.borrow_records (
    id BIGSERIAL PRIMARY KEY,
    member_id BIGINT,
    firebase_uid TEXT,
    email TEXT,
    student_id TEXT,
    book_id BIGINT,
    book_title TEXT NOT NULL,
    author TEXT,
    call_number TEXT,
    status TEXT NOT NULL DEFAULT 'borrowed',
    due_date TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.borrow_records ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow public all on notifications" ON public.notifications;
CREATE POLICY "Allow public all on notifications" ON public.notifications FOR ALL USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS "Allow public all on requests" ON public.requests;
CREATE POLICY "Allow public all on requests" ON public.requests FOR ALL USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS "Allow public all on borrow_records" ON public.borrow_records;
CREATE POLICY "Allow public all on borrow_records" ON public.borrow_records FOR ALL USING (true) WITH CHECK (true);

GRANT ALL ON TABLE public.notifications TO anon, authenticated, service_role;
GRANT ALL ON TABLE public.requests TO anon, authenticated, service_role;
GRANT ALL ON TABLE public.borrow_records TO anon, authenticated, service_role;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO anon, authenticated, service_role;

-- 9. Create 'authors', 'publishers', and 'categories' tables for Admin Catalog
CREATE TABLE IF NOT EXISTS public.authors (
    id BIGSERIAL PRIMARY KEY,
    name TEXT NOT NULL,
    bio TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.publishers (
    id BIGSERIAL PRIMARY KEY,
    name TEXT NOT NULL,
    address TEXT,
    contact TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.categories (
    id BIGSERIAL PRIMARY KEY,
    name TEXT NOT NULL,
    description TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.authors ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.publishers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow public all on authors" ON public.authors;
CREATE POLICY "Allow public all on authors" ON public.authors FOR ALL USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS "Allow public all on publishers" ON public.publishers;
CREATE POLICY "Allow public all on publishers" ON public.publishers FOR ALL USING (true) WITH CHECK (true);

DROP POLICY IF EXISTS "Allow public all on categories" ON public.categories;
CREATE POLICY "Allow public all on categories" ON public.categories FOR ALL USING (true) WITH CHECK (true);

GRANT ALL ON TABLE public.authors TO anon, authenticated, service_role;
GRANT ALL ON TABLE public.publishers TO anon, authenticated, service_role;
GRANT ALL ON TABLE public.categories TO anon, authenticated, service_role;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO anon, authenticated, service_role;

-- 10. Create 'fines' table for Admin Fines Management & Member Outstanding Fines
CREATE TABLE IF NOT EXISTS public.fines (
    id BIGSERIAL PRIMARY KEY,
    member_id BIGINT,
    firebase_uid TEXT,
    email TEXT,
    student_id TEXT,
    member_name TEXT,
    book_title TEXT,
    reason TEXT DEFAULT 'Late return fine',
    amount NUMERIC(10, 2) NOT NULL DEFAULT 0.00,
    status TEXT NOT NULL DEFAULT 'unpaid',
    created_at TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE public.fines ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow public all on fines" ON public.fines;
CREATE POLICY "Allow public all on fines" ON public.fines FOR ALL USING (true) WITH CHECK (true);

GRANT ALL ON TABLE public.fines TO anon, authenticated, service_role;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO anon, authenticated, service_role;
