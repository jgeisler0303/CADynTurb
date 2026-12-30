function s= readEDSummary(sum_file)
% Mass properties from an ElastoDyn summary file (*.ED.sum, written with SumPrint):
% rotor mass and inertia about the shaft (kg, kg m^2), and per blade (blade 1) mass,
% second and first mass moment about the root and the centre of mass (kg, kg m^2, kg m, m).
txt= fileread(sum_file);
num= @(label) str2double(regexp(txt, [label '\s*\([^)]*\)\s*([-+\d.eE]+)'], 'tokens', 'once'));
s.rotor_mass= num('Rotor Mass');
s.rotor_inertia= num('Rotor Inertia');
s.blade_mass= num('\n\s*Mass');
s.blade_second_moment= num('Second Mass Moment');
s.blade_first_moment= num('First Mass Moment');
s.blade_cm= num('Center of Mass');
s.tower_mass= num('Tower Mass');
end
