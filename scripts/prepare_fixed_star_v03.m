function prepare_fixed_star_v03(destination)
%PREPARE_FIXED_STAR_V03 Wire STAR directly in a fresh verified ZIP copy.
% The upstream simulation runner can then use the same block IDs and API.
root=fileparts(fileparts(mfilename('fullpath')));
if nargin<1, destination=fullfile(root,'results','raw','fixed-star-v03'); end
assert(~isfolder(destination) || isempty(dir(fullfile(destination,'RM108_StarTHD_v0_3'))), ...
    'Provide a fresh destination for the extracted model.');
archive=fullfile(root,'.refs','RM108_StarTHD_v0_3.zip');
assert(isfile(archive),'Obtain the release ZIP and verify SHA-256 before building.');
[status,sha]=system(sprintf('certutil -hashfile "%s" SHA256',archive));
assert(status==0 && contains(lower(sha), ...
    '0801916ab9f7f21931ad8539b1d66170e7113a82ee967b2b14aafe3ae33aa31f'), ...
    'Unexpected v0.3 release ZIP hash.');
unzip(archive,destination);
folder='v0.3_rm108_star_7kHz_thd_optimized';
package=fullfile(destination,'RM108_StarTHD_v0_3');
model='PMSM6T_RM108_StarTHD_v0_3_dev';
file=fullfile(package,'model','development',folder,[model '.slx']);
load_system(file);
cleanup=onCleanup(@() close_system(model,0));
byId=@(id) Simulink.ID.getFullName(sprintf('%s:%d',model,id));

% STAR K_cmd=[0 1 0 1 0 0 0]. K2 and K4 formed the neutral;
% the other paths were open. Connect the three far winding terminals
% directly and retain the original two-capacitor DC-link series connection.
active=byId(1946);
remove=[1991 1997 2003 2009 2015 2020 1948 1954 1955:1968 1985 2044:2049 2057 2058 2034:2036];
for id=remove, erase(id); end
clearWire(1949,'RConn',1);
clearWire(1950,'LConn',1);
join(active,1949,'RConn',1,1950,'LConn',1);
for id=1796:1798, erase(id); end
for port=4:6, clearWire(753,'LConn',port); end
set_param(byId(753),'winding_type','ee.enum.electromech.statorconfiguration.wye', ...
    'zero_sequence','ee.enum.park.zerosequence.exclude');
for phase=1:3
    clearWire(1018,'RConn',phase);
    join(byId(1481),1018,'RConn',phase,753,'LConn',phase);
end

% Retain only the selected bridge. Replace the topology-dependent output
% map with the identity map it used in STAR and remove its sixth input.
for id=[1616 1759 1840 1580 1882 2037 2060 2059 2073 1827 1826], erase(id); end
rt=sfroot;
chart=rt.find('-isa','Stateflow.EMChart','Path',byId(1822));
chart.Script=sprintf('function [Ua,Ub,Uc] = fcn(v1,v2,v3)\nUa=v1; Ub=v2; Uc=v3;\nend\n');

% Label the fixed state for the original matrix runner's verification.
sink=byId(2074);
add_block('simulink/Sources/Constant',[model '/FixedStarVerification'], ...
    'Value','0','Position',[125 670 155 695]);
line=add_line(model,'FixedStarVerification/1',[get_param(sink,'Name') '/1']);
set_param(line,'Name','topology_state');
ports=get_param([model '/FixedStarVerification'],'PortHandles');
set_param(ports.Outport,'DataLogging','on');
save_system(model,file);
fprintf('FIXED_STAR_SAVED %s\n',file);

    function erase(id)
        % Delete attached Simulink branches before dropping affected inports.
        path=byId(id);
        p=get_param(path,'PortHandles');
        for pt=[p.Inport p.Outport]
            ln=get_param(pt,'Line');
            if ln~=-1, delete_line(ln); end
        end
        delete_block(path);
    end
    function join(system,id1,side1,i1,id2,side2,i2)
        a=get_param(byId(id1),'PortHandles');
        b=get_param(byId(id2),'PortHandles');
        add_line(system,a.(side1)(i1),b.(side2)(i2),'autorouting','on');
    end
    function clearWire(id,side,index)
        p=get_param(byId(id),'PortHandles');
        ln=get_param(p.(side)(index),'Line');
        if ln~=-1, delete_line(ln); end
    end
end
