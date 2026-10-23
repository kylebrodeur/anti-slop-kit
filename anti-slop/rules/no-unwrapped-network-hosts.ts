import { defineRule } from "@oxlint/plugins";
import type { ESTree, SourceCode } from "@oxlint/plugins";

type Options = { hosts?: string[]; allowedImports?: string[]; };
function normalizeOptions(raw: unknown): Options {
  if (!raw || typeof raw !== "object") return {};
  const o = raw as Record<string, unknown>;
  return { hosts: Array.isArray(o.hosts) ? (o.hosts as string[]) : undefined, allowedImports: Array.isArray(o.allowedImports) ? (o.allowedImports as string[]) : undefined };
}
function hostMatches(url: string, pattern: string): boolean {
  if (pattern.includes("*")) {
    const esc = pattern.replace(/[.+^${}()|[\]\\]/g, "\\$&");
    const rx = esc.replace(/\*\*/g, ".*").replace(/\*/g, "[^/]*");
    return new RegExp(rx).test(url);
  }
  return url.includes(pattern);
}
function literalUrl(node: ESTree.Node | null | undefined): string | null {
  if (!node) return null;
  if (node.type === "Literal" && typeof (node as any).value === "string") return (node as any).value;
  if (node.type === "TemplateLiteral" && (node as any).expressions.length === 0) return (node as any).quasis[0].value.cooked ?? null;
  return null;
}
function hasAllowedImport(sourceCode: SourceCode, allowed: string[]): boolean {
  const text = (sourceCode as any).text ?? "";
  for (const pref of allowed) {
    if (text.includes('from "'+pref) || text.includes("from '"+pref) || text.includes('require("'+pref) || text.includes("require('"+pref)) return true;
  }
  const ast = (sourceCode as any).ast as any;
  if (ast?.body) {
    for (const n of ast.body) {
      if (n.type === "ImportDeclaration") {
        const src = n.source.value as string;
        if (allowed.some(p => src === p || src.startsWith(p))) return true;
      }
    }
  }
  return false;
}
export const noUnwrappedNetworkHostsRule = defineRule({
  meta: {
    type: "problem",
    docs: { description: "Disallow direct network calls to configured hosts outside allowed import boundaries." },
    messages: {
      unwrapped: "Direct network call to '{{host}}' must go through an allowed import ({{allowed}}). Move this call behind {{allowed}}.",
      badConfig: "no-unwrapped-network-hosts requires hosts + allowedImports arrays (both non-empty).",
    },
    schema: [{ type: "object", properties: { hosts: { type: "array", items: { type: "string" } }, allowedImports: { type: "array", items: { type: "string" } } } }],
  },
  create(context) {
    const raw = (context.options as unknown[])?.[0];
    const opts = normalizeOptions(raw);
    if (!opts.hosts || !opts.allowedImports) return {};
    if (opts.hosts.length === 0 || opts.allowedImports.length === 0) {
      let reported = false;
      return { Program() { if (!reported) { reported = true; context.report({ node: context.sourceCode.ast as unknown as ESTree.Node, messageId: "badConfig" }); } } };
    }
    const hosts = opts.hosts; const allowed = opts.allowedImports;
    return {
      CallExpression(node) {
        const first = (node as any).arguments?.[0];
        if (!first) return;
        const url = literalUrl(first as ESTree.Node);
        if (!url) return;
        const matched = hosts.find(h => hostMatches(url, h));
        if (!matched) return;
        if (hasAllowedImport(context.sourceCode, allowed)) return;
        context.report({ node, messageId: "unwrapped", data: { host: matched, allowed: allowed.join(", ") } });
      },
      NewExpression(node) {
        if ((node.callee as any).type === "Identifier" && (node.callee as any).name === "URL") {
          const first = (node as any).arguments?.[0];
          if (!first) return;
          const url = literalUrl(first as ESTree.Node);
          if (!url) return;
          const matched = hosts.find(h => hostMatches(url, h));
          if (!matched) return;
          if (hasAllowedImport(context.sourceCode, allowed)) return;
          context.report({ node, messageId: "unwrapped", data: { host: matched, allowed: allowed.join(", ") } });
        }
      },
    };
  },
});
