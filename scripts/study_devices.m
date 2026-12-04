function devices=study_devices()
%STUDY_DEVICES Import traceable typical device data and screening limits.
root=fileparts(fileparts(mfilename('fullpath')));
devices=readtable(fullfile(root,'config','device_library.csv'),'TextType','string');
assert(all(devices.Rds25_Ohm>0) && all(devices.RthJC_KperW>0));
end
