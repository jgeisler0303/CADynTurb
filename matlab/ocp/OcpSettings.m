classdef OcpSettings
    % List of all numbers of an optimal control problem with unit, kind and source.
    %
    % Kinds:
    %   spec         limit or property of the turbine, from a document or file
    %   derived      calculated from other values (the source gives the formula)
    %   numerical    solver setting; the result should hardly depend on it
    %   requirement  design choice
    %
    % s= OcpSettings();
    % s= s.add('omega_rated', 1.2671, 'rad/s', 'spec', 'DISCON.F90: PC_RefSpd/GBRatio');
    % v= s.get('omega_rated');
    % T= s.table();
    %
    % add replaces an existing number of the same name.

    properties (SetAccess= private)
        names= {}
        values= {}
        units= {}
        tags= {}
        sources= {}
    end

    properties (Constant)
        valid_tags= {'spec', 'derived', 'numerical', 'requirement'}
    end

    methods
        function obj= add(obj, name, value, unit, tag, source)
            if ~ismember(tag, obj.valid_tags)
                error('OcpSettings: tag "%s" of "%s" is not one of %s', tag, name, strjoin(obj.valid_tags, ', '))
            end
            if isempty(source)
                error('OcpSettings: "%s" has no source', name)
            end
            i= find(strcmp(obj.names, name), 1);
            if isempty(i)
                i= numel(obj.names)+1;
            end
            obj.names{i}= name;
            obj.values{i}= value;
            obj.units{i}= unit;
            obj.tags{i}= tag;
            obj.sources{i}= source;
        end

        function v= get(obj, name)
            i= find(strcmp(obj.names, name), 1);
            if isempty(i)
                error('OcpSettings: unknown number "%s"', name)
            end
            v= obj.values{i};
        end

        function tf= has(obj, name)
            tf= any(strcmp(obj.names, name));
        end

        function obj= merge(obj, other)
            for i= 1:numel(other.names)
                obj= obj.add(other.names{i}, other.values{i}, other.units{i}, other.tags{i}, other.sources{i});
            end
        end

        function T= table(obj)
            val_str= cellfun(@(v) strtrim(mat2str(v, 6)), obj.values, 'UniformOutput', false);
            T= cell2table([obj.names(:) val_str(:) obj.units(:) obj.tags(:) obj.sources(:)], ...
                'VariableNames', {'name', 'value', 'unit', 'tag', 'source'});
        end

        function s= struct(obj)
            s= struct();
            for i= 1:numel(obj.names)
                s.(obj.names{i})= struct('value', obj.values{i}, 'unit', obj.units{i}, ...
                    'tag', obj.tags{i}, 'source', obj.sources{i});
            end
        end
    end
end
