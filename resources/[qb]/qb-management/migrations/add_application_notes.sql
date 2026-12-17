-- Reviewer notes on applications. qb-management also does this by itself on start, so running it is optional.
-- Safe to run once; it errors with "Duplicate column name" if the columns already exist.
ALTER TABLE `mgmt_applications`
  ADD COLUMN `review_notes` text DEFAULT NULL,
  ADD COLUMN `reviewed_by` varchar(100) DEFAULT NULL,
  ADD COLUMN `reviewed_at` timestamp NULL DEFAULT NULL;
