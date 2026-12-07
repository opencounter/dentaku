require 'set'

module Dentaku
  module Type
    class SolutionSet
      def initialize
        @solutions = {}
        @order = {}
        @mentioned_by = Hash.new { |hash, key| hash[key] = Set.new }
        @unsettled = Set.new
      end

      def substitute(expr)
        fetch(expr) do
          expr.map { |e| substitute(e) }
        end
      end

      # e.g. [:syntax, :ast], [:param, :foo, :a1]
      # abstract -> concrete
      # Rewriting every solution on each add was quadratic; only those that mention the new key can change.
      def add_solution(constraint, &simplify)
        constraint = constraint.map_rhs(&method(:substitute))
        key = constraint.lhs.expression_hash
        add_constraint(constraint)
        track(key)

        affected = (@mentioned_by[key] | @unsettled | [key]).sort_by { |k| @order[k] }
        affected.each { |k| @solutions[k] = @solutions[k].map_rhs(&method(:substitute)) }
        affected.each { |k| @solutions[k] = simplify.call(@solutions[k]) } if simplify
        affected.each { |k| track(k) }

        self
      end

      def has_key?(expr)
        @solutions.has_key?(expr.expression_hash)
      end

      def add_constraint(constraint)
        key = constraint.lhs.expression_hash
        @order[key] ||= @order.size
        @solutions[key] = constraint
      end

      def [](expr)
        @solutions.fetch(expr.expression_hash)
      end

      def fetch(expr, &blk)
        blk ||= lambda { raise KeyError }
        key = expr.expression_hash

        if @solutions.key?(key)
          @solutions[key].rhs
        else
          blk.call
        end
      end

      def resolved_type_of(ast)
        fetch(Expression.syntax(ast)).resolve
      rescue KeyError
        Type.abstract
      end

      def inspect
        "<SolutionSet \n#{@solutions.values.map(&:inspect).join("\n")} >"
      end

      def each(&blk)
        @solutions.values.each(&blk)
      end

      private

      # Unsettled: still mentions a solved key or holds a key_of, so later
      # adds may rewrite it even though it doesn't mention the new key.
      def track(key)
        settled = true
        each_subexpression(@solutions[key].rhs) do |expr|
          hash = expr.expression_hash
          @mentioned_by[hash] << key
          settled = false if expr.key_of? || @solutions.key?(hash)
        end
        settled ? @unsettled.delete(key) : @unsettled.add(key)
      end

      def each_subexpression(expr, &blk)
        yield expr
        expr.children.each { |child| each_subexpression(child, &blk) }
      end
    end
  end
end
