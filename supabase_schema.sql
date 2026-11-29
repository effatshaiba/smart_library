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
