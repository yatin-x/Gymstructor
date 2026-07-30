-- Allow users to delete their own completed sets from Records.
create policy "sessions delete own" on public.sessions
  for delete using (auth.uid() = user_id);
