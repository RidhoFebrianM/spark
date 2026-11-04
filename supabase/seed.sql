-- DEVELOPMENT SEED ONLY. Never run against staging/production.
-- Capacities are the upper bound of PRD 3.1's indicative ranges; min_capacity = 1 until facility admin confirms.
-- Room features, layouts, hours and buffers are PLACEHOLDERS (PRD open questions 7 and 12).

insert into public.departments (name, code) values
  ('Unit Uji Coba (DEV)', 'DEV');

insert into public.rooms
  (name, code, description, configuration_type, max_capacity, location,
   setup_buffer_minutes, cleanup_buffer_minutes, allowed_layouts)
values
  ('R. Anwijzing', 'ANW', 'Ruangan rapat', 'standalone', 15, 'UBP Kepri', 15, 15, '{round_table,u_shape}'),
  ('R. PLTD', 'PLTD', 'Ruangan besar', 'standalone', 80, 'UBP Kepri', 15, 15, '{round_table,u_shape,workshop,seminar}'),
  ('R. UBP (Full)', 'UBP', 'Ruangan UBP utuh', 'full', 80, 'UBP Kepri', 15, 15, '{round_table,u_shape,workshop,seminar}'),
  ('R. Rapat Manager', 'MGR', 'Ruangan rapat kecil', 'standalone', 10, 'UBP Kepri', 15, 15, '{round_table}');

insert into public.rooms
  (name, code, description, configuration_type, parent_resource_id, max_capacity, location,
   setup_buffer_minutes, cleanup_buffer_minutes, allowed_layouts)
select v.name, v.code, v.description, 'partition', p.id, 25, 'UBP Kepri', 15, 15, '{round_table,u_shape,workshop}'
from public.rooms p,
  (values ('R. UBP A', 'UBP-A', 'Bagian pertama ruangan UBP'),
          ('R. UBP B', 'UBP-B', 'Bagian kedua ruangan UBP')) as v(name, code, description)
where p.code = 'UBP';

insert into public.room_features (room_id, feature_type, quantity)
select r.id, f.feature_type::public.facility_type, f.quantity
from public.rooms r
join (values
  ('ANW', 'tv', 1),
  ('PLTD', 'projector', 1), ('PLTD', 'microphone', 4), ('PLTD', 'speaker', 2),
  ('PLTD', 'pointer', 1), ('PLTD', 'conference_camera', 1),
  ('UBP', 'projector', 1), ('UBP', 'microphone', 4), ('UBP', 'speaker', 2),
  ('UBP', 'pointer', 1), ('UBP', 'conference_camera', 1),
  ('UBP-A', 'tv', 1), ('UBP-B', 'tv', 1),
  ('MGR', 'tv', 1)
) as f(code, feature_type, quantity) on f.code = r.code;
